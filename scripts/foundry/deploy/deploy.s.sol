// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import {Upgrades} from "openzeppelin-foundry-upgrades/Upgrades.sol";
import "openzeppelin-foundry-upgrades/Options.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/utils/Strings.sol";
import {MockUSDT} from "../mock/MockUSDT.sol";
import {Treasury} from "../../../contracts/Treasury.sol";
import {RUSD} from "../../../contracts/RUSD.sol";
import {Config} from "../../../contracts/Config.sol";
import {Market} from "../../../contracts/Market.sol";
import {AaveAdapter} from "../../../contracts/Adapter/AaveAdapter.sol";
import {VenusAdapter} from "../../../contracts/Adapter/VenusAdapter.sol";
import {sRUSDVault} from "../../../contracts/sRUSDVault.sol";
import {Vault} from "../../../contracts/Vault.sol";

import {AccessManager} from "../../../contracts/access/AccessManager.sol";
import {AccessRoles} from "../../../contracts/access/AccessRoles.sol";




contract DeployRUSD is Script {

    function parseDeployConfig(string memory path) public returns (DeployConfig memory) {
        string memory json = vm.readFile(path);
        DeployConfig memory config;
        config.owner = abi.decode(vm.parseJson(json, ".owner"), (address));
        config.usdt = abi.decode(vm.parseJson(json, ".usdt"), (address));
        config.aavePool = abi.decode(vm.parseJson(json, ".aavePool"), (address));
        config.aaveToken = abi.decode(vm.parseJson(json, ".aaveToken"), (address));
        config.venusPool = abi.decode(vm.parseJson(json, ".venusPool"), (address));
        return config;
    }

    function run() external {
          uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
          vm.startBroadcast(deployerPrivateKey);
          string memory chainID = Strings.toString(block.chainid);
          bytes32 chainIDHash = keccak256(abi.encode(chainID));
          string memory root = vm.projectRoot();
          string memory path = string.concat(root, "/scripts/foundry/deploy_configs/", chainID, ".json");

          console.log("config path: ", path);
          DeployConfig memory deployConfig = parseDeployConfig(path);


         Options memory opts;
         opts.unsafeSkipAllChecks = true;

         AccessManager accessManager;


        address _accessManager = Upgrades.deployUUPSProxy(
            "AccessManager.sol",
            abi.encodeCall(AccessManager.initialize, (deployConfig.owner)),
            opts
        );

        accessManager = AccessManager(_accessManager);


        address rusd = Upgrades.deployUUPSProxy(
            "RUSD.sol", 
            abi.encodeCall(RUSD.initialize, (deployConfig.owner, _accessManager)),
            opts
         );
        address treasury = Upgrades.deployUUPSProxy(
            "Treasury.sol", 
            abi.encodeCall(Treasury.initialize, (deployConfig.usdt, rusd, deployConfig.owner, _accessManager)),
            opts
        );
        address config = Upgrades.deployUUPSProxy(
            "Config.sol",
            abi.encodeCall(Config.initialize, (treasury, deployConfig.owner)),
            opts
        );

        address market = Upgrades.deployUUPSProxy(
            "Market.sol",
            abi.encodeCall(Market.initialize, (treasury, config, deployConfig.owner,_accessManager)),
            opts
        );

        address aaveUSDTAdapter = Upgrades.deployUUPSProxy(
            "AaveAdapter.sol",
            abi.encodeCall(
                AaveAdapter.initialize,
                (deployConfig.usdt, deployConfig.aavePool, deployConfig.aaveToken, "aaveUSDTAdapter", deployConfig.owner)
            ),
            opts
        );


        address venusUSDTAdapter = Upgrades.deployUUPSProxy(
            "VenusAdapter.sol",
            abi.encodeCall(VenusAdapter.initialize, (deployConfig.usdt, deployConfig.venusPool, "venusUSDTAdapter", deployConfig.owner)),
            opts
        );


        address vault = Upgrades.deployUUPSProxy(
            "Vault.sol",
            abi.encodeCall(Vault.initialize, (deployConfig.usdt, deployConfig.owner, _accessManager)),
            opts
        );

        address srusd = Upgrades.deployUUPSProxy(
            "sRUSDVault.sol",
            abi.encodeCall(sRUSDVault.initialize, (rusd, config, market,deployConfig.owner)),
            opts
        );

        Config(config).addVault(deployConfig.usdt, address(vault), Config.AssetConfig({
            isActive: true,          
            maxSupply: 100000000000000000000000000000000,      
            minDeposit: 1,     
            riskLevel: 1,        
            name: "USDT Vault"          
        }));


        Vault(vault).addLendingAdapter(1, address(aaveUSDTAdapter));
        Vault(vault).addLendingAdapter(2, address(venusUSDTAdapter));

        // Set vault address in adapters for access control
        AaveAdapter(aaveUSDTAdapter).setVault(address(vault));
        VenusAdapter(venusUSDTAdapter).setVault(address(vault));

        Config(config).registerAdapter(deployConfig.usdt, 1, address(aaveUSDTAdapter));
        Config(config).registerAdapter(deployConfig.usdt, 2, address(venusUSDTAdapter));

        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 5000;
        ratios[1] = 5000;
        Vault(vault).setAllocationRatios(adapterIds, ratios);

        accessManager.grantRole(AccessRoles.MINT_RUSD_ROLE, address(market));
        accessManager.grantRole(AccessRoles.MINT_RUSD_ROLE, address(treasury));
        accessManager.grantRole(AccessRoles.TREASURY_ROLE, address(market));
        accessManager.grantRole(AccessRoles.TREASURY_ROLE, address(srusd));
        accessManager.grantRole(AccessRoles.VAULT_ROLE, address(srusd));
        accessManager.grantRole(AccessRoles.VAULT_ROLE, address(market));

        // Set sRUSDVault and Market addresses in Treasury
        Treasury(treasury).setSRUSDVault(srusd);
        Treasury(treasury).setMarket(market);
        
        console.log("accessManager: ", _accessManager);
        console.log("rusd: ", rusd);
        console.log("treasury: ", treasury);
        console.log("config: ", config);
        console.log("market: ", market);
        console.log("aaveUSDTAdapter: ", aaveUSDTAdapter);
        console.log("venusUSDTAdapter: ", venusUSDTAdapter);
        console.log("vault: ", vault);
        console.log("sRUSDVault: ", srusd);
    }
}


struct DeployConfig {
    address owner; 
    address usdt;
    address aaveToken;
    address aavePool;
    address venusPool;
}
