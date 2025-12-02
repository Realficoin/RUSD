// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "openzeppelin-foundry-upgrades/Options.sol";
import {Upgrades} from "openzeppelin-foundry-upgrades/Upgrades.sol";

import {RUSD} from "../../../contracts/RUSD.sol";
import {Treasury} from "../../../contracts/Treasury.sol";
import {Config} from "../../../contracts/Config.sol";
import {Market} from "../../../contracts/Market.sol";

import {AaveAdapter} from "../../../contracts/Adapter/AaveAdapter.sol";
import {VenusAdapter} from "../../../contracts/Adapter/VenusAdapter.sol";
import {Vault} from "../../../contracts/Vault.sol";
import {sRUSDVault} from "../../../contracts/sRUSDVault.sol";

import {AccessManager} from "../../../contracts/access/AccessManager.sol";
import {AccessRoles} from "../../../contracts/access/AccessRoles.sol";




contract BaseTest is Test {
     address deployer;
     address USDT = 0x55d398326f99059fF775485246999027B3197955;
     address USDTWhale = 0x8894E0a0c962CB723c1976a4421c95949bE2D4E3;
     address aavePool=0x6807dc923806fE8Fd134338EABCA509979a7e0cB;
     address aaveToken=0xa9251ca9DE909CB71783723713B21E4233fbf1B1;
     address venusPool=0xfD5840Cd36d94D7229439859C0112a4185BC0255;
     address owner=0x2c9672cCD0052b984d3f10d355D3760694202D05;  
     Options opts;
     //accessManager
     AccessManager public accessManager;
     
     RUSD public rusd;
     Treasury public treasury;
     Config public config;
     Market public market;
     AaveAdapter public aaveUSDTAdapter;
     VenusAdapter public venusUSDTAdapter;
     Vault public vault;
     sRUSDVault public srusd;

     function setUpTest() public {
         vm.createSelectFork(
            string.concat("https://bsc-mainnet.infura.io/v3/", vm.envString("INFURA_API_KEY"))
        );
        opts.unsafeSkipAllChecks = true;


        //accessManager
        address _accessManager = Upgrades.deployUUPSProxy(
            "AccessManager.sol",
            abi.encodeCall(AccessManager.initialize, (owner)),
            opts
        );
        accessManager = AccessManager(_accessManager);

        //rusd
        address _rusd = Upgrades.deployUUPSProxy(
            "RUSD.sol", 
            abi.encodeCall(RUSD.initialize, (owner, _accessManager)),
            opts
        );
        rusd = RUSD(_rusd);

        //treasury
        address _treasury = Upgrades.deployUUPSProxy(
            "Treasury.sol", 
            abi.encodeCall(Treasury.initialize, (USDT, _rusd, owner, _accessManager)),
            opts
        );
        treasury = Treasury(_treasury);

        //config 
        address _config = Upgrades.deployUUPSProxy(
            "Config.sol",
            abi.encodeCall(Config.initialize, (_treasury, owner)),
            opts
        );
        config = Config(_config);

        //market
        address _market = Upgrades.deployUUPSProxy(
            "Market.sol",
            abi.encodeCall(Market.initialize, (_treasury, _config, owner, _accessManager)),
            opts
        );
        market = Market(_market);


        //aaveUSDTAdapter
        address _aaveUSDTAdapter = Upgrades.deployUUPSProxy(
            "AaveAdapter.sol",
            abi.encodeCall(
                AaveAdapter.initialize,
                (USDT, aavePool, aaveToken, "aaveUSDTAdapter", owner)
            ),
            opts
        );
        aaveUSDTAdapter = AaveAdapter(_aaveUSDTAdapter);

        //venusUSDTAdapter
        address _venusUSDTAdapter = Upgrades.deployUUPSProxy(
            "VenusAdapter.sol",
            abi.encodeCall(
                VenusAdapter.initialize,
                (USDT, venusPool, "venusUSDTAdapter", owner)
            ),
            opts
        );
        venusUSDTAdapter = VenusAdapter(_venusUSDTAdapter);

        //vault
        address _vault = Upgrades.deployUUPSProxy(
            "Vault.sol",
            abi.encodeCall(Vault.initialize, (USDT, owner, _accessManager)),
            opts
        );
        vault = Vault(_vault);

        //sRUSDVault
        address _srusd = Upgrades.deployUUPSProxy(
            "sRUSDVault.sol",
            abi.encodeCall(sRUSDVault.initialize, (_rusd, _config,_market, owner)),
            opts
        );
        srusd = sRUSDVault(_srusd);


        deployer = address(1);
        

        vm.startPrank(owner);
        config.addVault(USDT, address(vault), Config.AssetConfig({
            isActive: true,          
            maxSupply: 1000000000000000000000000,      
            minDeposit: 1,     
            riskLevel: 1,        
            name: "USDT Vault"          
        }));

        accessManager.grantRole(AccessRoles.MINT_RUSD_ROLE, address(market));
        accessManager.grantRole(AccessRoles.MINT_RUSD_ROLE, address(treasury));
        accessManager.grantRole(AccessRoles.TREASURY_ROLE, address(market));
        accessManager.grantRole(AccessRoles.TREASURY_ROLE, address(srusd));
        accessManager.grantRole(AccessRoles.VAULT_ROLE, address(srusd));
        accessManager.grantRole(AccessRoles.VAULT_ROLE, address(market));

        // Set sRUSDVault and Market addresses in Treasury
        treasury.setSRUSDVault(_srusd);
        treasury.setMarket(_market);

        

        //rusd.addAuthorized(address(market));
        //rusd.addAuthorized(address(srusd));
        //rusd.addAuthorized(address(treasury));
        // treasury.addAuthorized(address(market));
        // treasury.addAuthorized(address(srusd));
        vault.addLendingAdapter(1, address(aaveUSDTAdapter));
        vault.addLendingAdapter(2, address(venusUSDTAdapter));

        // Set vault address in adapters for access control
        aaveUSDTAdapter.setVault(address(vault));
        venusUSDTAdapter.setVault(address(vault));

        config.registerAdapter(USDT, 1, address(aaveUSDTAdapter));
        config.registerAdapter(USDT, 2, address(venusUSDTAdapter));

        //test
        accessManager.grantRole(AccessRoles.MINT_RUSD_ROLE, address(deployer));
        // rusd.addAuthorized(address(deployer));
        vm.stopPrank();

       
     }

     function testSkip() public {}
}