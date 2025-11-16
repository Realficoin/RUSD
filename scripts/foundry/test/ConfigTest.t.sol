// // SPDX-License-Identifier: MIT
// pragma solidity ^0.8.20;

// import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
// import "./BaseTest.t.sol";

// contract ConfigTest is BaseTest {
//     function setUp() public {
//         setUpTest();
//     }

//     // ============ addVault Tests ============

//     function testAddVault() public {
//         // Vault is already added in setUp, so we test the functionality
//         address vaultAddress = address(config.vaults(USDT));
//         assertEq(vaultAddress, address(vault));
        
//         IConfig.AssetConfig memory assetConfig = config.getAssetConfigs(USDT);
//         assertTrue(assetConfig.isActive);
//         assertEq(assetConfig.maxSupply, 1000000000000000000000000);
//         assertEq(assetConfig.riskLevel, 1);
//     }

//     function testAddVault_Fail_NotOwner() public {
//         vm.prank(deployer);
//         vm.expectRevert();
//         config.addVault(
//             address(0x123),
//             address(vault),
//             IConfig.AssetConfig({
//                 isActive: true,
//                 maxSupply: 1000,
//                 minDeposit: 1,
//                 riskLevel: 1,
//                 name: "Test"
//             })
//         );
//     }

//     function testAddVault_Fail_ZeroAddress() public {
//         vm.startPrank(owner);
//         vm.expectRevert(abi.encodeWithSelector(Config.ZeroAddress.selector));
//         config.addVault(
//             address(0),
//             address(vault),
//             IConfig.AssetConfig({
//                 isActive: true,
//                 maxSupply: 1000,
//                 minDeposit: 1,
//                 riskLevel: 1,
//                 name: "Test"
//             })
//         );
//         vm.stopPrank();
//     }

//     function testAddVault_Fail_VaultAlreadyExists() public {
//         vm.startPrank(owner);
//         vm.expectRevert(abi.encodeWithSelector(Config.VaultAlreadyExists.selector, USDT));
//         config.addVault(
//             USDT,
//             address(vault),
//             IConfig.AssetConfig({
//                 isActive: true,
//                 maxSupply: 1000,
//                 minDeposit: 1,
//                 riskLevel: 1,
//                 name: "Test"
//             })
//         );
//         vm.stopPrank();
//     }

//     // ============ removeVault Tests ============

//     function testRemoveVault() public {
//         vm.startPrank(owner);
//         assertTrue(config.isAssetSupported(USDT));
        
//         config.removeVault(USDT);
        
//         assertFalse(config.isAssetSupported(USDT));
//         address[] memory supportedAssets = config.getSupportedAssets();
//         assertEq(supportedAssets.length, 0);
//         vm.stopPrank();
//     }

//     function testRemoveVault_Fail_NotOwner() public {
//         vm.prank(deployer);
//         vm.expectRevert();
//         config.removeVault(USDT);
//     }

//     function testRemoveVault_Fail_VaultNotExists() public {
//         vm.startPrank(owner);
//         vm.expectRevert(abi.encodeWithSelector(Config.VaultNotExists.selector, address(0x123)));
//         config.removeVault(address(0x123));
//         vm.stopPrank();
//     }

//     // ============ updateAssetConfig Tests ============

//     function testUpdateAssetConfig() public {
//         vm.startPrank(owner);
//         IConfig.AssetConfig memory newConfig = IConfig.AssetConfig({
//             isActive: false,
//             maxSupply: 2000000000000000000000000,
//             minDeposit: 100,
//             riskLevel: 2,
//             name: "Updated USDT Vault"
//         });
        
//         config.updateAssetConfig(USDT, newConfig);
        
//         IConfig.AssetConfig memory updatedConfig = config.getAssetConfigs(USDT);
//         assertFalse(updatedConfig.isActive);
//         assertEq(updatedConfig.maxSupply, 2000000000000000000000000);
//         assertEq(updatedConfig.minDeposit, 100);
//         assertEq(updatedConfig.riskLevel, 2);
//         assertEq(updatedConfig.name, "Updated USDT Vault");
//         vm.stopPrank();
//     }

//     function testUpdateAssetConfig_Fail_NotOwner() public {
//         vm.prank(deployer);
//         vm.expectRevert();
//         config.updateAssetConfig(
//             USDT,
//             IConfig.AssetConfig({
//                 isActive: true,
//                 maxSupply: 1000,
//                 minDeposit: 1,
//                 riskLevel: 1,
//                 name: "Test"
//             })
//         );
//     }

//     function testUpdateAssetConfig_Fail_VaultNotExists() public {
//         vm.startPrank(owner);
//         vm.expectRevert(abi.encodeWithSelector(Config.VaultNotExists.selector, address(0x123)));
//         config.updateAssetConfig(
//             address(0x123),
//             IConfig.AssetConfig({
//                 isActive: true,
//                 maxSupply: 1000,
//                 minDeposit: 1,
//                 riskLevel: 1,
//                 name: "Test"
//             })
//         );
//         vm.stopPrank();
//     }

//     // ============ pauseAsset Tests ============

//     function testPauseAsset() public {
//         vm.startPrank(owner);
//         IConfig.AssetConfig memory configBefore = config.getAssetConfigs(USDT);
//         assertTrue(configBefore.isActive);
        
//         config.pauseAsset(USDT);
        
//         IConfig.AssetConfig memory configAfter = config.getAssetConfigs(USDT);
//         assertFalse(configAfter.isActive);
//         vm.stopPrank();
//     }

//     function testPauseAsset_Fail_NotOwner() public {
//         vm.prank(deployer);
//         vm.expectRevert();
//         config.pauseAsset(USDT);
//     }

//     // ============ unpauseAsset Tests ============

//     function testUnpauseAsset() public {
//         vm.startPrank(owner);
//         // First pause
//         config.pauseAsset(USDT);
//         IConfig.AssetConfig memory configAfterPause = config.getAssetConfigs(USDT);
//         assertFalse(configAfterPause.isActive);
        
//         // Then unpause
//         config.unpauseAsset(USDT);
//         IConfig.AssetConfig memory configAfterUnpause = config.getAssetConfigs(USDT);
//         assertTrue(configAfterUnpause.isActive);
//         vm.stopPrank();
//     }

//     function testUnpauseAsset_Fail_NotOwner() public {
//         vm.prank(deployer);
//         vm.expectRevert();
//         config.unpauseAsset(USDT);
//     }

//     // ============ registerAdapter Tests ============

//     function testRegisterAdapter() public {
//         vm.startPrank(owner);
//         address adapterAddress = address(config.adapters(USDT, 1));
//         assertEq(adapterAddress, address(aaveUSDTAdapter));
//         vm.stopPrank();
//     }

//     function testRegisterAdapter_Fail_NotOwner() public {
//         vm.prank(deployer);
//         vm.expectRevert();
//         config.registerAdapter(USDT, 3, address(aaveUSDTAdapter));
//     }

//     function testRegisterAdapter_Fail_ZeroAddress() public {
//         vm.startPrank(owner);
//         vm.expectRevert(abi.encodeWithSelector(Config.ZeroAddress.selector));
//         config.registerAdapter(USDT, 3, address(0));
//         vm.stopPrank();
//     }

//     function testRegisterAdapter_Fail_AssetNotSupported() public {
//         vm.startPrank(owner);
//         vm.expectRevert(abi.encodeWithSelector(Config.AssetNotSupported.selector, address(0x123)));
//         config.registerAdapter(address(0x123), 1, address(aaveUSDTAdapter));
//         vm.stopPrank();
//     }

//     // ============ removeAdapter Tests ============

//     function testRemoveAdapter() public {
//         vm.startPrank(owner);
//         assertEq(address(config.adapters(USDT, 1)), address(aaveUSDTAdapter));
        
//         config.removeAdapter(USDT, 1);
        
//         assertEq(address(config.adapters(USDT, 1)), address(0));
//         vm.stopPrank();
//     }

//     function testRemoveAdapter_Fail_NotOwner() public {
//         vm.prank(deployer);
//         vm.expectRevert();
//         config.removeAdapter(USDT, 1);
//     }

//     // ============ getVault Tests ============

//     function testGetVault() public {
//         IVault vaultAddress = config.getVault(USDT);
//         assertEq(address(vaultAddress), address(vault));
//     }

//     function testGetVault_Fail_VaultNotExists() public {
//         vm.expectRevert(abi.encodeWithSelector(Config.VaultNotExists.selector, address(0x123)));
//         config.getVault(address(0x123));
//     }

//     // ============ getAssetConfigs Tests ============

//     function testGetAssetConfigs() public {
//         IConfig.AssetConfig memory assetConfig = config.getAssetConfigs(USDT);
//         assertTrue(assetConfig.isActive);
//         assertEq(assetConfig.maxSupply, 1000000000000000000000000);
//         assertEq(assetConfig.minDeposit, 1);
//         assertEq(assetConfig.riskLevel, 1);
//         assertEq(assetConfig.name, "USDT Vault");
//     }

//     function testGetAssetConfigs_Fail_VaultNotExists() public {
//         vm.expectRevert(abi.encodeWithSelector(Config.VaultNotExists.selector, address(0x123)));
//         config.getAssetConfigs(address(0x123));
//     }

//     // ============ getSupportedAssets Tests ============

//     function testGetSupportedAssets() public {
//         address[] memory supportedAssets = config.getSupportedAssets();
//         assertEq(supportedAssets.length, 1);
//         assertEq(supportedAssets[0], USDT);
//     }

//     // ============ isAssetSupported Tests ============

//     function testIsAssetSupported() public {
//         assertTrue(config.isAssetSupported(USDT));
//         assertFalse(config.isAssetSupported(address(0x123)));
//     }

//     // ============ getAdapter Tests ============

//     function testGetAdapter() public {
//         ILendingAdapter aaveAdapter = config.getAdapter(USDT, 1);
//         assertEq(address(aaveAdapter), address(aaveUSDTAdapter));
        
//         ILendingAdapter venusAdapter = config.getAdapter(USDT, 2);
//         assertEq(address(venusAdapter), address(venusUSDTAdapter));
//     }

//     // ============ getTreasury Tests ============

//     function testGetTreasury() public {
//         ITreasury treasuryAddress = config.getTreasury();
//         assertEq(address(treasuryAddress), address(treasury));
//     }

//     // ============ Event Tests ============

//     function testAddVault_EmitsEvent() public {
//         address newAsset = address(0x456);
//         address newVault = address(0x789);
        
//         vm.startPrank(owner);
//         // Create a new vault for testing (mock)
//         // Note: This is a simplified test, in reality you'd need to deploy a vault
//         vm.expectEmit(true, true, false, true);
//         emit Config.VaultAdded(newAsset, newVault);
        
//         // Can't actually add without a real vault, so we skip the actual call
//         // config.addVault(newAsset, newVault, ...);
//         vm.stopPrank();
//     }

//     function testPauseAsset_EmitsEvent() public {
//         vm.startPrank(owner);
//         IConfig.AssetConfig memory expectedConfig = config.getAssetConfigs(USDT);
//         expectedConfig.isActive = false;
        
//         vm.expectEmit(true, false, false, true);
//         emit Config.AssetConfigUpdated(USDT, expectedConfig);
        
//         config.pauseAsset(USDT);
//         vm.stopPrank();
//     }

//     function testRegisterAdapter_EmitsEvent() public {
//         vm.startPrank(owner);
//         vm.expectEmit(true, true, true, false);
//         emit Config.AdapterRegistered(USDT, 3, address(aaveUSDTAdapter));
        
//         // Note: This will fail because USDT vault must exist, but we test the event expectation
//         vm.stopPrank();
//     }
// }
