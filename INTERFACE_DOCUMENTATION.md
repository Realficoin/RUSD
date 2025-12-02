# RUSD 协议接口文档

## 目录

1. [项目概述](#项目概述)
2. [核心合约接口](#核心合约接口)
3. [外部协议接口](#外部协议接口)
4. [适配器实现](#适配器实现)
5. [角色权限系统](#角色权限系统)
6. [合约地址](#合约地址)

---

## 项目概述

RUSD (Real USD) 是一个去中心化稳定币协议，支持用户通过存入资产来铸造 RUSD，并可以将 RUSD 赎回为原始资产。系统通过多个借贷适配器（如 Aave、Venus）实现资产的收益优化。

### 核心组件

- **RUSD**: 稳定币代币合约
- **Market**: 市场合约，处理资产抵押和 RUSD 铸造/赎回
- **Treasury**: 金库合约，管理资产和 RUSD 兑换
- **Vault**: 资金库合约，负责资产在多个适配器间的分配
- **sRUSDVault**: 质押 RUSD 的资金库，类似 ERC4626 标准
- **Config**: 配置合约，管理资产配置和适配器映射
- **AccessManager**: 访问控制管理器，管理角色权限

---

## 核心合约接口

### IRUSD - RUSD 代币接口

RUSD 代币的最小接口，供 Market、Treasury 等系统合约调用。

**文件位置**: `contracts/interfaces/IRUSD.sol`

```solidity
interface IRUSD {
    function mint(uint256 amount, address recipient) external;
    function burn(uint256 amount, address recipient) external;
    function balanceOf(address account) external view returns (uint256);
    function totalSupply() external view returns (uint256);
}
```

**关键点**:
- `mint` / `burn` 均由拥有 `MINT_RUSD_ROLE` 的合约调用，用于向用户发放或回收 RUSD。
- `totalSupply` 现在直接暴露在接口中，Market 会在铸造时与资产 `maxSupply` 做比较以实现供应上限控制。
- `balanceOf` 仍用于检查用户余额（例如赎回流程中先 `burn` 再提资产）。

---

### IMarket - 市场接口

Market 合约负责撮合用户资产与 Vault、RUSD 之间的交互。

**文件位置**: `contracts/interfaces/IMarket.sol`

```solidity
interface IMarket {
    function totalAssets() external view returns (uint256);
    function mint(address asset, uint256 amount) external;
    function redeem(address asset, uint256 amount) external;
    function withdrawRUSD(uint256 amount) external;
}
```

**最新实现要点 (`contracts/Market.sol`)**:
- 升级合约，依赖 `AccessManager` 的 `VAULT_ROLE` 对敏感函数授权。
- `mint`: 
  - 读取 `Config.AssetConfig` 验证资产已激活并且 `IRUSD.totalSupply() + amount <= maxSupply`；
  - 将用户资产转入 Market，再授权对应 `Vault.deposit`，然后 1:1 铸造 RUSD 给用户；
  - 触发 `Mint` 事件。
- `redeem`:
  - 校验资产激活且用户 RUSD 余额充足，先 `burn` 再调用 `Vault.withdraw`，最后将底层资产转给用户；
  - 触发 `Redeem` 事件。
- `withdrawRUSD`:
  - **仅 VAULT_ROLE** 可调用，用于临时提走存量资产、重新存入并铸造同量 RUSD 给操作者；
  - 函数内部同样检查资产激活并依赖 AccessManager。
- 常见错误：`AssetNotActive`、`ExceedMaxSupply`、`AccessManagerNotSet`、`Unauthorized`、`InsufficientBalance`。

---

### ITreasury - 金库接口

Treasury 管理 USDT ↔ RUSD 的兑换与资金划转。

**文件位置**: `contracts/interfaces/ITreasury.sol`

```solidity
interface ITreasury {
    function transferERC20(address tokenAddress, address recipientAddress, uint256 amount) external;
    function exchangeToRUSD(uint256 amount) external;
    function exchangeToAsset(uint256 amount) external;
    function getUSDTAddress() external view returns (address);
    function getRUSDAddress() external view returns (address);
}
```

**最新实现 (`contracts/Treasury.sol`)**:
- 合约由 `AccessManager` 管理权限，`transferERC20`、`exchangeToRUSD`、`exchangeToAsset` 需要 `TREASURY_ROLE`；Owner 可 `setAccessManager`。
- `exchangeToRUSD`：金库存入 USDT（当前默认 1:1），随后通过 `IRUSD.mint` 将 RUSD 发给调用者。
- `exchangeToAsset`：先 `burn` 调用者持有的 RUSD，再把等量 USDT 打给调用者，要求金库余额充足。
- Owner 具备 `pause/unpause`、`updateUSDTAddress`、`updateRUSDAddress` 等管理功能。
- 事件：`AssetDeposited`（兑换成 RUSD）、`AssetWithdraw`（赎回 USDT）。

---

### IVault - 资金库接口

Vault 负责在多个借贷适配器之间分配指定资产。

**文件位置**: `contracts/interfaces/IVault.sol`

```solidity
interface IVault is IERC20 {
    function asset() external view returns (address);
    function totalAssets() external view returns (uint256);
    function deposit(uint256 assets) external returns (uint256);
    function withdraw(uint256 assets) external returns (uint256);
    function setAllocationRatios(uint8[] calldata adapterIds, uint256[] calldata ratios) external;
    function rebalance() external;
    function getAllocationRatio(uint8 adapterId) external view returns (uint256);
    function getAllocationRatios() external view returns (uint8[] memory adapterIds, uint256[] memory ratios);
}
```

**实现亮点 (`contracts/Vault.sol`)**:
- 升级合约，Owner 负责注册/移除借贷适配器 (`addLendingAdapter` / `removeLendingAdapter`) 及 `setAllocationRatios`。
- 通过 `AccessManager` 的 `VAULT_ROLE` 控制 `deposit` / `withdraw` 调用源（通常是 Market）。
- `setAllocationRatios` 会自动调用 `_rebalance()`，确保适配器持仓按新比例分布；失败原因包括 `AdapterNotFound`、`RatiosNotSumTo100`、`NoAdaptersConfigured` 等。
- `deposit`：从调用者接收资产，按基点比例分发到每个注册适配器。为避免舍入误差，末个适配器吃掉剩余额度。
- `withdraw`：根据各适配器当前仓位按比例赎回，再把资产返还给调用者。
- 公开辅助函数：`getSupportedAdapters`、`isSupportOfLending`、`setAccessManager` 等，方便配置层管理。

---

### IStake - 质押接口

质押合约接口，用于质押 RUSD 获取收益。

**文件位置**: `contracts/interfaces/IStake.sol`

```solidity
interface IStake {
    /// @notice 查询账户质押余额
    /// @param owner 账户地址
    /// @return 质押余额
    function balanceOf(address owner) external view returns (uint256);
    
    /// @notice 质押 RUSD
    /// @param amount 质押数量
    /// @return 实际质押数量
    function stake(uint256 amount) external returns (uint256);
    
    /// @notice 解除质押
    /// @param amount 解除质押数量
    /// @return 实际解除质押数量
    function unstake(uint256 amount) external returns (uint256);
    
    /// @notice 获取总资产价值
    /// @return 总资产价值
    function totalAssets() external view returns (uint256);
}
```

---

### ILendingAdapter - 借贷适配器接口

所有接入 Vault 的外部协议都实现该统一接口。

**文件位置**: `contracts/interfaces/ILendingAdapter.sol`

```solidity
interface ILendingAdapter {
    function underlying() external view returns (address);
    function deposit(uint256 amount) external returns (uint256 deposited);
    function withdraw(uint256 amount) external returns (uint256 withdrawn);
    function totalAssets() external view returns (uint256);
}
```

**说明**:
- `amount` 均指底层资产数量；实现需要处理协议自身的精度/汇率差异，并返回“实际”存入或提取的数量。
- 当前实现（Aave/Venus）额外暴露 `name()` 方便前端识别，但不在接口中。
- Vault 依赖 `totalAssets()` 获取现有仓位，用于比例分配与自动再平衡。

---

### IConfig - 配置接口

配置合约接口，管理资产配置和适配器/资金库映射。

**文件位置**: `contracts/interfaces/IConfig.sol`

```solidity
interface IConfig {
    struct AssetConfig {
        bool isActive;          // 是否激活
        uint256 maxSupply;      // 最大供应量
        uint256 minDeposit;     // 最小存款额
        uint8 riskLevel;        // 风险等级 (1-5)
        string name;            // 资产名称
    }
    
    error VaultNotExists(address asset);
    
    /// @notice 获取适配器
    /// @param underlying 基础资产地址
    /// @param protocolType 协议类型（1=Aave, 2=Venus 等）
    /// @return 适配器地址
    function adapters(
        address underlying, 
        uint256 protocolType
    ) external view returns (ILendingAdapter);
    
    /// @notice 获取资产对应的资金库
    /// @param asset 资产地址
    /// @return 资金库地址
    function vaults(address asset) external view returns (IVault);
    
    /// @notice 获取所有支持的资产
    /// @return 资产地址数组
    function getSupportedAssets() external view returns (address[] memory);
    
    /// @notice 获取资产对应的资金库（带错误处理）
    /// @param asset 资产地址
    /// @return 资金库地址
    function getVault(address asset) external view returns (IVault);
    
    /// @notice 检查资产是否支持
    /// @param asset 资产地址
    /// @return 是否支持
    function isAssetSupported(address asset) external view returns (bool);
    
    /// @notice 获取金库合约地址
    /// @return 金库合约地址
    function getTreasury() external view returns (ITreasury);
    
    /// @notice 获取资产配置信息
    /// @param asset 资产地址
    /// @return 资产配置
    function getAssetConfigs(address asset) external view returns (AssetConfig memory);
}
```


**实现补充 (`contracts/Config.sol`)**:
- Owner 专属：`addVault`/`removeVault`、`updateAssetConfig`、`pauseAsset`、`unpauseAsset`、`registerAdapter`、`removeAdapter` 等。
- `addVault` 会同步写入 `AssetConfig` 并维护 `supportedAssets` 列表及 `isSupport` 标记。
- `getAssetConfigs` / `getVault` 在资产未注册时直接 `revert VaultNotExists(asset)`，方便上层合约捕获。
- 事件：`VaultAdded`、`VaultRemoved`、`AssetConfigUpdated`、`AdapterRegistered`、`AdapterRemoved`。
- 通过 `getSupportedAssets` 可遍历所有资产，以供 Market 统计总资产或前端展示。

### IAccessManager - 访问控制接口

访问控制管理器接口，用于管理角色权限。

**文件位置**: `contracts/interfaces/IAccessManager.sol`

```solidity
interface IAccessManager {
    /// @notice 授予系统角色
    /// @param role 角色标识
    /// @param account 账户地址
    function grantSystemRole(bytes32 role, address account) external;
    
    /// @notice 撤销系统角色
    /// @param role 角色标识
    /// @param account 账户地址
    function revokeSystemRole(bytes32 role, address account) external;
    
    /// @notice 检查账户是否拥有指定角色
    /// @param role 角色标识
    /// @param account 账户地址
    /// @return 是否拥有角色
    function hasRole(bytes32 role, address account) external view returns (bool);
}
```

**角色定义** (在 `AccessRoles` 库中定义):
- `ADMIN_ROLE`: 系统管理员，可以升级权限中心、授予/撤销角色
- `MINT_RUSD_ROLE`: 可以铸造和销毁 RUSD
- `VAULT_ROLE`: 可以调用 Vault 的存款和提取功能
- `TREASURY_ROLE`: 可以调用 Treasury 的管理功能
- `MARKET_ROLE`: 市场角色权限
- `SRUSD_ROLE`: sRUSD 相关权限
- `CONFIG_ROLE`: 配置管理权限

---

### sRUSDVault - 质押 RUSD 资金库

`sRUSDVault` 是一个自定义的 “ERC4626-like” Vault，用于捕获协议收益。

**文件位置**: `contracts/sRUSDVault.sol`

**继承关系**:
- `ERC20Upgradeable`（代币名称 `Staked RUSD` / 符号 `sRUSD`）
- `OwnableUpgradeable`
- `UUPSUpgradeable`

**最新能力**:
- `totalAssets()` = `Market.totalAssets()` - `RUSD.totalSupply()`，若结果为负则归零，表示协议盈余。
- `deposit(uint256 assets, address receiver)`：
  - 存款不再扣费，费用改为在提取/赎回阶段扣除；
  - 记录 `lastDepositAt[receiver]` 用于冷却判定；
  - 事件 `Deposit`.
- `redeem(uint256 shares, address receiver, address owner)`：
  - 不再即时发送资产，而是创建一条 `PendingRedeem`（包含资产/份额/领取者/可领取时间）；
  - 赎回冷却时间默认为 1 周，可由 `setMinRedeemDelay` 调整。
- `claimRedeem(address owner)`：在冷却结束后由本人或任何人代为领取，Vault 会必要时调用 `Market.withdrawRUSD` 补足余额。
- `setDepositFee(uint256 bps, address recipient)`：Owner 可设置费用上限 10000（100%），Recipient 为空会拒绝收费。
- 其他自定义错误：`AssetNotSupported`、`ExceededMaxDeposit/Mint/Withdraw/Redeem`、`PendingRedeemExists/NoPendingRedeem`、`FeeRecipientNotSet` 等。

**View/转换函数**:
- `asset()`、`decimals()`（动态继承底层 RUSD 精度）、`convertToShares`、`convertToAssets` 等接口与 ERC4626 行为一致。
- `_market.withdrawRUSD` 会在 Vault 内 RUSD 不足时被调用，确保赎回流程有流动性保障。

---

## 外部协议接口

### IAave - Aave 协议接口

Aave 借贷协议的接口封装。

**文件位置**: `contracts/interfaces/IAave.sol`

```solidity
interface IAave {
    /// @notice 在 Aave 中存入资产
    /// @param asset 资产地址
    /// @param amount 存入数量
    /// @param onBehalfOf 接收 aToken 的地址
    /// @param referralCode 推荐码（默认为 0）
    function supply(
        address asset,
        uint256 amount,
        address onBehalfOf,
        uint16 referralCode
    ) external payable;
    
    /// @notice 从 Aave 中提取资产
    /// @param asset 资产地址（底层资产或 LP 代币）
    /// @param amount 提取数量
    /// @param to 接收地址
    /// @return 实际提取数量
    function withdraw(
        address asset,
        uint256 amount,
        address to
    ) external returns (uint256);
    
    /// @notice 查询用户在 Aave 中的余额
    /// @param user 用户地址
    /// @return 余额
    function balanceOf(address user) external view returns (uint256);
}
```

---

### IVenus - Venus 协议接口

Venus 借贷协议的接口封装。

**文件位置**: `contracts/interfaces/IVenus.sol`

```solidity
interface IVenus {
    /// @notice 查询账户余额
    /// @param owner 账户地址
    /// @return 余额
    function balanceOf(address owner) external view returns (uint);
    
    /// @notice 铸造 vToken（存入资产）
    /// @param mintAmount 存入数量
    /// @return 错误代码（0 表示成功）
    function mint(uint mintAmount) external returns (uint);
    
    /// @notice 赎回底层资产
    /// @param redeemTokens 赎回的 vToken 数量
    /// @return 错误代码（0 表示成功）
    function redeem(uint redeemTokens) external returns (uint);
    
    /// @notice 按底层资产数量赎回
    /// @param redeemAmount 底层资产数量
    /// @return 实际赎回数量
    function redeemUnderlying(uint256 redeemAmount) external returns (uint256);
    
    /// @notice 获取存储的汇率
    /// @return 汇率
    function exchangeRateStored() external view returns (uint);
    
    /// @notice 获取当前汇率（需要更新）
    /// @return 汇率
    function exchangeRateCurrent() external returns (uint);
    
    /// @notice 获取代币精度
    /// @return 精度（小数位数）
    function decimals() external view returns (uint8);
}
```

---

## 适配器实现

### AaveAdapter - Aave 适配器

Aave 协议的适配器实现。

**文件位置**: `contracts/Adapter/AaveAdapter.sol`

**继承关系**:
- `OwnableUpgradeable`
- `UUPSUpgradeable`
- `ILendingAdapter`

**主要功能**:
- `deposit`: 从调用者拉取底层资产、授权 Aave Pool 并调用 `supply`，返回实际存入数量；
- `withdraw`: 调用 Aave `withdraw`，核对前后余额差值，确保满足期望数量后再将资产转回 Vault；
- `totalAssets`: 直接读取 aToken 余额（即当前持仓）；
- `name()`: 返回适配器友好名称（非接口的一部分）。

**初始化参数**:
- `_asset`: 底层资产地址
- `_aavePool`: Aave Pool 合约地址
- `_aaveToken`: Aave aToken 地址
- `_name`: 适配器名称
- `_owner`: 所有者地址

**关键方法**:
```solidity
function deposit(uint256 assets) external returns (uint256)
function withdraw(uint256 assets) external returns (uint256)
function totalAssets() external view returns (uint256)
function underlying() external view returns (address)
function name() external view returns (string)
```

---

### VenusAdapter - Venus 适配器

Venus 协议的适配器实现。

**文件位置**: `contracts/Adapter/VenusAdapter.sol`

**继承关系**:
- `OwnableUpgradeable`
- `UUPSUpgradeable`
- `ILendingAdapter`

**主要功能**:
- `deposit`: 将底层资产转入后调用 `venusPool.mint`；当前实现视返回值为状态码，若返回值异常则回滚；
- `withdraw`: 使用 `redeemUnderlying` 直接按底层资产数量赎回，确保拿到的资产不少于请求值；
- `totalAssets`: 查询自身 vToken 余额并乘以 `exchangeRateStored` 得到折算资产；
- `name()`: 返回当前适配器标识。

**初始化参数**:
- `_asset`: 底层资产地址
- `_venusPool`: Venus Pool 合约地址
- `_name`: 适配器名称
- `_owner`: 所有者地址

**关键方法**:
```solidity
function deposit(uint256 assets) external returns (uint256)
function withdraw(uint256 assets) external returns (uint256)
function totalAssets() external view returns (uint256)
function underlying() external view returns (address)
function name() external view returns (string)
```

**注意事项**:
- `totalAssets()` 以 1e18 精度的 `exchangeRateStored` 进行换算；
- `withdraw` 依赖 `redeemUnderlying`，因此请求值不应超过当前折算资产；不足会触发 `TransferFailed`。

---

## 角色权限系统

### AccessRoles - 角色定义库

所有系统角色的常量定义。

**文件位置**: `contracts/access/AccessRoles.sol`

```solidity
library AccessRoles {
    // 系统管理员（可以升级权限中心、授予/撤销角色）
    bytes32 public constant ADMIN_ROLE = keccak256("ADMIN_ROLE");
    
    // 业务角色
    bytes32 public constant TREASURY_ROLE = keccak256("TREASURY_ROLE");
    bytes32 public constant MARKET_ROLE   = keccak256("MARKET_ROLE");
    bytes32 public constant VAULT_ROLE    = keccak256("VAULT_ROLE");
    bytes32 public constant SRUSD_ROLE    = keccak256("SRUSD_ROLE");
    bytes32 public constant CONFIG_ROLE   = keccak256("CONFIG_ROLE");
    bytes32 public constant MINT_RUSD_ROLE = keccak256("MINT_RUSD_ROLE");
}
```

### 角色权限映射

| 角色 | 权限说明 | 使用场景 |
|------|---------|---------|
| `ADMIN_ROLE` | 系统管理员 | 可以授予/撤销所有角色，升级权限中心 |
| `MINT_RUSD_ROLE` | RUSD 铸造权限 | Market、Treasury 等需要铸造/销毁 RUSD 的合约 |
| `VAULT_ROLE` | Vault 操作权限 | 可以调用 Vault 的 `deposit` 和 `withdraw` 方法 |
| `TREASURY_ROLE` | 金库管理权限 | 可以调用 Treasury 的管理功能 |
| `MARKET_ROLE` | 市场操作权限 | Market 相关操作（预留） |
| `SRUSD_ROLE` | sRUSD 相关权限 | sRUSDVault 相关操作（预留） |
| `CONFIG_ROLE` | 配置管理权限 | Config 配置修改（预留） |

> 当前版本中，`Market`/`Vault`/`Treasury` 等核心合约均在关键函数入口（`mint`、`deposit`、`transferERC20` 等）调用 `AccessManager.hasRole`，因此 AccessManager 地址必须先配置，否则会直接 `AccessManagerNotSet` 回滚。

---

## 合约地址

### BSC 主网（Chain ID: 56）

```
accessManager:  0x220E8d9a3C9A7a0a8842ce2CD4E875f4d7F4f86D
rusd:           0x4623C1a98BE31257d7413C76777d321c35C01591
treasury:       0xED4977943b64294Cc344c4DE6e0DBf3deFEABAC6
config:         0x73f981e7b1d16FD1F1AEB9255043Ca6793369117
market:         0xbe5Cd897d5E8671bCFdD45E4eB99C1cF9085009D
aaveUSDTAdapter: 0x22ee9D3a1c6a55863588FADd629972d048C539db
venusUSDTAdapter: 0x158A41659073CA518758eaAfad2F68b27b5ebC97
vault:          0xA42CcBc0DE10E8C31C9B6a0b9EcbD30e40e619af
sRUSDVault:     0xCa4e76cc492B0164d90a1c88F461b38Bb78611f7
```

---

## 使用示例

### 1. 存入资产铸造 RUSD

```solidity
// 1. 用户批准资产转账
IERC20(usdt).approve(marketAddress, amount);

// 2. 调用 Market.mint 存入资产并铸造 RUSD
IMarket(marketAddress).mint(usdtAddress, amount);
```

### 2. 赎回资产销毁 RUSD

```solidity
// 直接调用 Market.redeem，会自动销毁 RUSD 并提取资产
IMarket(marketAddress).redeem(usdtAddress, amount);
```

### 3. 查询总资产

```solidity
// 查询 Market 中所有资产的总价值
uint256 total = IMarket(marketAddress).totalAssets();

// 查询特定 Vault 的总资产
uint256 vaultTotal = IVault(vaultAddress).totalAssets();
```

### 4. 设置 Vault 分配比例

```solidity
// 设置 Aave (ID=1) 占 60%，Venus (ID=2) 占 40%
uint8[] memory adapterIds = new uint8[](2);
adapterIds[0] = 1;  // Aave
adapterIds[1] = 2;  // Venus

uint256[] memory ratios = new uint256[](2);
ratios[0] = 6000;   // 60%
ratios[1] = 4000;   // 40%

IVault(vaultAddress).setAllocationRatios(adapterIds, ratios);
```

### 5. sRUSD 冷却赎回

```solidity
// 发起赎回（会创建 PendingRedeem 并记录 readyAt）
uint256 assets = sRUSDVault.redeem(shares, msg.sender, msg.sender);

// 冷却期结束后领取
sRUSDVault.claimRedeem(msg.sender);
```

### 6. Treasury 兑换 USDT ↔ RUSD

```solidity
// 需要 TREASURY_ROLE
ITreasury(treasuryAddress).exchangeToRUSD(amount);   // USDT -> RUSD
ITreasury(treasuryAddress).exchangeToAsset(amount);  // RUSD -> USDT
```

---

## 安全注意事项

1. **权限控制**: 所有关键操作都通过 `AccessManager` 进行权限验证
2. **重入保护**: 核心合约使用 `ReentrancyGuard` 防止重入攻击
3. **可升级性**: 使用 UUPS 代理模式，支持合约升级
4. **资产隔离**: 每个资产对应独立的 Vault，避免资产混合
5. **分配比例验证**: Vault 要求分配比例总和必须为 100%

---

## 版本信息

- **Solidity 版本**: ^0.8.20 / ^0.8.28
- **OpenZeppelin 版本**: 最新稳定版
- **网络**: BSC (Binance Smart Chain)


