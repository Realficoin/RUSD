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

RUSD 代币的基础接口，用于铸造和销毁代币。

**文件位置**: `contracts/interfaces/IRUSD.sol`

```solidity
interface IRUSD {
    /// @notice 铸造指定数量的 RUSD 给指定地址
    /// @param amount 铸造数量
    /// @param recipient 接收地址
    function mint(uint256 amount, address recipient) external;
    
    /// @notice 销毁指定地址的 RUSD
    /// @param amount 销毁数量
    /// @param recipient 拥有 RUSD 的地址
    function burn(uint256 amount, address recipient) external;
    
    /// @notice 查询账户余额
    /// @param account 账户地址
    /// @return 账户余额
    function balanceOf(address account) external view returns (uint256);
}
```

**权限要求**:
- `mint`: 需要 `MINT_RUSD_ROLE` 角色
- `burn`: 需要 `MINT_RUSD_ROLE` 角色（从指定地址销毁）或账户所有者（自己销毁）

---

### IMarket - 市场接口

市场合约接口，处理资产的抵押和 RUSD 的铸造/赎回。

**文件位置**: `contracts/interfaces/IMarket.sol`

```solidity
interface IMarket {
    /// @notice 获取所有资产的总价值
    /// @return 总资产价值
    function totalAssets() external view returns (uint256);
    
    /// @notice 通过存入资产铸造 RUSD
    /// @param asset 资产地址
    /// @param amount 存入数量
    function mint(address asset, uint256 amount) external;
    
    /// @notice 通过赎回资产销毁 RUSD
    /// @param asset 资产地址
    /// @param amount 赎回数量
    function redeem(address asset, uint256 amount) external;
    
    /// @notice Vault 角色调用，提取 RUSD 并重新存入
    /// @param assets 提取数量
    function withdrawRUSD(uint256 assets) external;
}
```

**功能说明**:
- `mint`: 存入资产到对应 Vault，按比例分配到多个适配器，然后铸造等量的 RUSD
- `redeem`: 销毁 RUSD，从 Vault 提取资产（按比例从各适配器提取）
- `withdrawRUSD`: 仅限 Vault 角色，用于提取 RUSD 并重新存入以增加收益

**权限要求**:
- `withdrawRUSD`: 需要 `VAULT_ROLE` 角色

---

### ITreasury - 金库接口

金库合约接口，处理资产转移和 RUSD 兑换。

**文件位置**: `contracts/interfaces/ITreasury.sol`

```solidity
interface ITreasury {
    /// @notice 转移 ERC20 代币
    /// @param tokenAddress 代币地址
    /// @param recipientAddress 接收地址
    /// @param amount 转移数量
    function transferERC20(
        address tokenAddress, 
        address recipientAddress, 
        uint256 amount
    ) external;
    
    /// @notice 将资产兑换为 RUSD
    /// @param amount 资产数量
    function exchangeToRUSD(uint256 amount) external;
    
    /// @notice 将 RUSD 兑换为资产
    /// @param amount RUSD 数量
    function exchangeToAsset(uint256 amount) external;
    
    /// @notice 获取 USDT 地址
    /// @return USDT 代币地址
    function getUSDTAddress() external view returns (address);
    
    /// @notice 获取 RUSD 地址
    /// @return RUSD 代币地址
    function getRUSDAddress() external view returns (address);
}
```

**权限要求**:
- `transferERC20`: 需要 `TREASURY_ROLE` 角色
- `exchangeToRUSD`: 需要 `TREASURY_ROLE` 角色
- `exchangeToAsset`: 需要 `TREASURY_ROLE` 角色

---

### IVault - 资金库接口

资金库合约接口，管理资产在多个借贷适配器间的分配。

**文件位置**: `contracts/interfaces/IVault.sol`

```solidity
interface IVault is IERC20 {
    /// @notice 获取基础资产地址
    /// @return 资产地址
    function asset() external view returns (address);
    
    /// @notice 获取总资产价值
    /// @return 总资产价值
    function totalAssets() external view returns (uint256);
    
    /// @notice 存入资产，按分配比例分配到各个适配器
    /// @param assets 存入数量
    /// @return 实际存入数量
    function deposit(uint256 assets) external returns (uint256);
    
    /// @notice 提取资产，按比例从各个适配器提取
    /// @param assets 提取数量
    /// @return 实际提取数量
    function withdraw(uint256 assets) external returns (uint256);
    
    /// @notice 设置适配器分配比例
    /// @param adapterIds 适配器 ID 数组
    /// @param ratios 比例数组（基点，10000 = 100%）
    function setAllocationRatios(
        uint8[] calldata adapterIds, 
        uint256[] calldata ratios
    ) external;
    
    /// @notice 重新平衡资产分配
    function rebalance() external;
    
    /// @notice 获取适配器的分配比例
    /// @param adapterId 适配器 ID
    /// @return 分配比例（基点）
    function getAllocationRatio(uint8 adapterId) external view returns (uint256);
    
    /// @notice 获取所有适配器的分配比例
    /// @return adapterIds 适配器 ID 数组
    /// @return ratios 比例数组
    function getAllocationRatios() external view returns (
        uint8[] memory adapterIds, 
        uint256[] memory ratios
    );
}
```

**功能说明**:
- 支持多个借贷适配器（如 Aave、Venus）
- 按配置的分配比例自动分配资产到各个适配器
- 提取时按比例从各适配器提取
- 支持手动或自动重新平衡资产分配

**权限要求**:
- `deposit`: 需要 `VAULT_ROLE` 角色
- `withdraw`: 需要 `VAULT_ROLE` 角色
- `setAllocationRatios`: 仅所有者
- `rebalance`: 仅所有者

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

借贷适配器统一接口，所有借贷协议适配器都必须实现此接口。

**文件位置**: `contracts/interfaces/ILendingAdapter.sol`

```solidity
interface ILendingAdapter {
    /// @notice 获取基础资产地址
    /// @return 基础资产地址
    function underlying() external view returns (address);
    
    /// @notice 存入资产
    /// @param amount 存入数量
    /// @return deposited 实际存入数量
    function deposit(uint256 amount) external returns (uint256 deposited);
    
    /// @notice 提取资产
    /// @param amount 提取数量
    /// @return withdrawn 实际提取数量
    function withdraw(uint256 amount) external returns (uint256 withdrawn);
    
    /// @notice 获取适配器当前持有的总资产（以基础资产计价）
    /// @return 总资产价值
    function totalAssets() external view returns (uint256);
}
```

**功能说明**:
- 统一接口，使得 Vault 可以无缝地与不同的借贷协议交互
- 每个适配器封装特定协议的实现细节
- 返回实际存入/提取数量，以处理可能的精度差异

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

---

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

质押 RUSD 的资金库合约，实现类似 ERC4626 的标准接口，允许用户质押 RUSD 获取收益。

**文件位置**: `contracts/sRUSDVault.sol`

**继承关系**:
- `ERC20Upgradeable` (代币名称: "Staked RUSD", 符号: "sRUSD")
- `OwnableUpgradeable`
- `UUPSUpgradeable`

**主要功能**:
- 存入 RUSD，获得 sRUSD 份额
- 赎回 sRUSD，获得 RUSD（有冷却期限制）
- 自动计算收益分配
- 支持延迟赎回机制

**关键方法**:

```solidity
/// @notice 存入资产，获得份额
/// @param assets 存入的 RUSD 数量
/// @param receiver 接收 sRUSD 的地址
/// @return 获得的 sRUSD 份额
function deposit(uint256 assets, address receiver) public returns (uint256)

/// @notice 赎回份额，获得资产
/// @param shares 赎回的 sRUSD 份额
/// @param receiver 接收 RUSD 的地址
/// @param owner sRUSD 的所有者
/// @return 获得的 RUSD 数量
function redeem(uint256 shares, address receiver, address owner) public returns (uint256)

/// @notice 将资产转换为份额
/// @param assets 资产数量
/// @return 对应的份额
function convertToShares(uint256 assets) public view returns (uint256)

/// @notice 将份额转换为资产
/// @param shares 份额数量
/// @return 对应的资产
function convertToAssets(uint256 shares) public view returns (uint256)

/// @notice 获取总资产价值（Market 总资产 - RUSD 总供应量）
/// @return 总资产价值
function totalAssets() public view returns (uint256)

/// @notice 设置最小赎回延迟时间
/// @param delay 延迟时间（秒）
function setMinRedeemDelay(uint256 delay) external onlyOwner
```

**特性说明**:
- **延迟赎回**: 用户存入后需要等待 `minRedeemDelay` 时间才能赎回
- **收益计算**: `totalAssets()` 返回 `Market.totalAssets() - RUSD.totalSupply()`，反映协议收益
- **份额转换**: 使用类似 ERC4626 的算法，根据总资产和总供应量计算份额和资产之间的转换

**错误类型**:
- `RedeemCooldownNotPassed`: 赎回冷却期未通过
- `InsufficientBalance`: 余额不足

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
- 将资产存入 Aave 协议
- 从 Aave 协议提取资产
- 查询当前持有的总资产价值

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
- 将资产存入 Venus 协议
- 从 Venus 协议提取资产
- 查询当前持有的总资产价值（考虑汇率）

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
```

**注意事项**:
- `totalAssets()` 方法会计算 vToken 余额乘以汇率，转换为底层资产数量
- 考虑了 vToken 和底层资产的小数位数差异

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

---

## 更新日志

- 初始版本: 包含核心接口定义和主要合约实现

---

*本文档最后更新于: 2024*

