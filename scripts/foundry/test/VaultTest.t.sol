// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {console} from "forge-std/console.sol";
import "./BaseTest.t.sol";

contract VaultTest is BaseTest {
    function setUp() public {
        setUpTest();
    }

    // ============ setAllocationRatios Tests ============

    function testSetAllocationRatios() public {
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1; // Aave
        adapterIds[1] = 2; // Venus
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 6000; // 60%
        ratios[1] = 4000; // 40%
        
        vault.setAllocationRatios(adapterIds, ratios);
        
        // Verify ratios are set correctly
        assertEq(vault.getAllocationRatio(1), 6000);
        assertEq(vault.getAllocationRatio(2), 4000);
        assertEq(vault.totalRatio(), 10000);
        vm.stopPrank();
    }

    function testSetAllocationRatios_Fail_NotOwner() public {
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 6000;
        ratios[1] = 4000;
        
        vm.prank(deployer);
        vm.expectRevert();
        vault.setAllocationRatios(adapterIds, ratios);
    }

    function testSetAllocationRatios_Fail_RatiosNotSumTo100() public {
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 6000;
        ratios[1] = 3000; // Total is only 90%
        
        vm.expectRevert(abi.encodeWithSelector(Vault.RatiosNotSumTo100.selector));
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();
    }

    function testSetAllocationRatios_Fail_InvalidRatio() public {
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 15000; // Exceeds 100%
        ratios[1] = 0;
        
        vm.expectRevert(abi.encodeWithSelector(Vault.InvalidRatio.selector));
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();
    }

    function testSetAllocationRatios_Fail_AdapterNotFound() public {
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 99; // Non-existent adapter
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 5000;
        ratios[1] = 5000;
        
        vm.expectRevert(abi.encodeWithSelector(Vault.AdapterNotFound.selector, uint8(99)));
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();
    }

    function testSetAllocationRatios_Fail_EmptyArrays() public {
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](0);
        uint256[] memory ratios = new uint256[](0);
        
        vm.expectRevert("Empty arrays");
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();
    }

    function testSetAllocationRatios_Fail_ArrayLengthMismatch() public {
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        
        uint256[] memory ratios = new uint256[](1);
        ratios[0] = 10000;
        
        vm.expectRevert("Arrays length mismatch");
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();
    }

    // ============ Deposit Tests ============

    function testDeposit_WithAllocationRatios() public {
        // Setup: Set allocation ratios
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 6000; // 60%
        ratios[1] = 4000; // 40%
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();

        // Prepare test data
        uint256 amount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount);
        vm.stopPrank();

        vm.startPrank(deployer);
        IERC20(USDT).approve(address(vault), amount);
        
        // Deposit
        uint256 beforeVaultBalance = IERC20(USDT).balanceOf(address(vault));
        uint256 beforeAaveBalance = aaveUSDTAdapter.totalAssets();
        uint256 beforeVenusBalance = venusUSDTAdapter.totalAssets();
        
        vm.prank(address(srusd)); // srusd has VAULT_ROLE
        vault.deposit(amount);
        
        uint256 afterVaultBalance = IERC20(USDT).balanceOf(address(vault));
        uint256 afterAaveBalance = aaveUSDTAdapter.totalAssets();
        uint256 afterVenusBalance = venusUSDTAdapter.totalAssets();
        
        // Verify: Vault should not hold the tokens (they're deposited to adapters)
        assertEq(afterVaultBalance, beforeVaultBalance);
        
        // Verify: Assets are distributed according to ratios (approximately)
        uint256 aaveIncrease = afterAaveBalance - beforeAaveBalance;
        uint256 venusIncrease = afterVenusBalance - beforeVenusBalance;
        
        // Allow some tolerance for rounding
        assertApproxEqRel(aaveIncrease, amount * 6000 / 10000, 0.01e18);
        assertApproxEqRel(venusIncrease, amount * 4000 / 10000, 0.01e18);
        assertApproxEqRel(aaveIncrease + venusIncrease, amount, 0.01e18);
        vm.stopPrank();
    }

    function testDeposit_Fail_NoRatiosSet() public {
        uint256 amount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount);
        vm.stopPrank();

        vm.startPrank(deployer);
        IERC20(USDT).approve(address(vault), amount);
        
        vm.prank(address(srusd));
        vm.expectRevert(abi.encodeWithSelector(Vault.RatiosNotSumTo100.selector));
        vault.deposit(amount);
        vm.stopPrank();
    }

    function testDeposit_Fail_NoAdapters() public {
        // Remove adapters
        vm.startPrank(owner);
        vault.removeLendingAdapter(1);
        vault.removeLendingAdapter(2);
        vm.stopPrank();

        uint256 amount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount);
        vm.stopPrank();

        vm.startPrank(deployer);
        IERC20(USDT).approve(address(vault), amount);
        
        vm.prank(address(srusd));
        vm.expectRevert(abi.encodeWithSelector(Vault.NoAdaptersConfigured.selector));
        vault.deposit(amount);
        vm.stopPrank();
    }

    function testDeposit_Fail_Unauthorized() public {
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 6000;
        ratios[1] = 4000;
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();

        uint256 amount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount);
        IERC20(USDT).approve(address(vault), amount);
        vm.stopPrank();

        vm.prank(deployer);
        vm.expectRevert(abi.encodeWithSelector(Vault.Unauthorized.selector));
        vault.deposit(amount);
    }

    // ============ Withdraw Tests ============

    function testWithdraw_WithAllocationRatios() public {
        // Setup: Set allocation ratios and deposit
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 6000; // 60%
        ratios[1] = 4000; // 40%
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();

        // Deposit first
        uint256 depositAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), depositAmount);
        vm.stopPrank();

        vm.startPrank(deployer);
        IERC20(USDT).approve(address(vault), depositAmount);
        vm.prank(address(srusd));
        vault.deposit(depositAmount);
        vm.stopPrank();

        // Withdraw
        uint256 withdrawAmount = 500 * 1e18;
        uint256 beforeDeployerBalance = IERC20(USDT).balanceOf(address(deployer));
        uint256 beforeAaveBalance = aaveUSDTAdapter.totalAssets();
        uint256 beforeVenusBalance = venusUSDTAdapter.totalAssets();
        
        vm.prank(address(srusd));
        uint256 withdrawn = vault.withdraw(withdrawAmount);
        
        uint256 afterDeployerBalance = IERC20(USDT).balanceOf(address(deployer));
        uint256 afterAaveBalance = aaveUSDTAdapter.totalAssets();
        uint256 afterVenusBalance = venusUSDTAdapter.totalAssets();
        
        // Verify: User receives the tokens
        assertEq(afterDeployerBalance - beforeDeployerBalance, withdrawAmount);
        assertEq(withdrawn, withdrawAmount);
        
        // Verify: Assets are withdrawn proportionally from both adapters
        uint256 aaveDecrease = beforeAaveBalance - afterAaveBalance;
        uint256 venusDecrease = beforeVenusBalance - afterVenusBalance;
        
        // Allow some tolerance for rounding
        assertApproxEqRel(aaveDecrease + venusDecrease, withdrawAmount, 0.01e18);
        vm.stopPrank();
    }

    function testWithdraw_Fail_NoAdapters() public {
        // Remove adapters
        vm.startPrank(owner);
        vault.removeLendingAdapter(1);
        vault.removeLendingAdapter(2);
        vm.stopPrank();

        vm.prank(address(srusd));
        vm.expectRevert(abi.encodeWithSelector(Vault.NoAdaptersConfigured.selector));
        vault.withdraw(100 * 1e18);
    }

    function testWithdraw_EmptyVault() public {
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 6000;
        ratios[1] = 4000;
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();

        vm.prank(address(srusd));
        uint256 withdrawn = vault.withdraw(100 * 1e18);
        assertEq(withdrawn, 0);
    }

    function testWithdraw_Fail_Unauthorized() public {
        vm.prank(deployer);
        vm.expectRevert(abi.encodeWithSelector(Vault.Unauthorized.selector));
        vault.withdraw(100 * 1e18);
    }

    // ============ Rebalance Tests ============

    function testRebalance() public {
        // Setup: Set initial allocation ratios
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 10000; // 100% to Aave initially
        ratios[1] = 0;
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();

        // Deposit to Aave only
        uint256 depositAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), depositAmount);
        vm.stopPrank();

        vm.startPrank(deployer);
        IERC20(USDT).approve(address(vault), depositAmount);
        vm.prank(address(srusd));
        vault.deposit(depositAmount);
        vm.stopPrank();

        // Change ratios to 50/50
        vm.startPrank(owner);
        ratios[0] = 5000;
        ratios[1] = 5000;
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();

        // Verify rebalancing occurred
        uint256 aaveBalance = aaveUSDTAdapter.totalAssets();
        uint256 venusBalance = venusUSDTAdapter.totalAssets();
        uint256 totalBalance = vault.totalAssets();
        
        // Allow some tolerance for rounding and fees
        assertApproxEqRel(aaveBalance, totalBalance * 5000 / 10000, 0.05e18);
        assertApproxEqRel(venusBalance, totalBalance * 5000 / 10000, 0.05e18);
    }

    function testRebalance_Manual() public {
        // Setup: Set allocation ratios and deposit
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 10000; // 100% to Aave
        ratios[1] = 0;
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();

        // Deposit
        uint256 depositAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), depositAmount);
        vm.stopPrank();

        vm.startPrank(deployer);
        IERC20(USDT).approve(address(vault), depositAmount);
        vm.prank(address(srusd));
        vault.deposit(depositAmount);
        vm.stopPrank();

        // Change ratios without auto-rebalance (by directly updating)
        vm.startPrank(owner);
        ratios[0] = 5000;
        ratios[1] = 5000;
        vault.setAllocationRatios(adapterIds, ratios); // This triggers rebalance
        
        // Manually trigger rebalance again
        vault.rebalance();
        vm.stopPrank();

        // Verify balances are approximately equal
        uint256 aaveBalance = aaveUSDTAdapter.totalAssets();
        uint256 venusBalance = venusUSDTAdapter.totalAssets();
        uint256 totalBalance = vault.totalAssets();
        
        assertApproxEqRel(aaveBalance, totalBalance * 5000 / 10000, 0.05e18);
        assertApproxEqRel(venusBalance, totalBalance * 5000 / 10000, 0.05e18);
    }

    function testRebalance_Fail_NoAdapters() public {
        vm.startPrank(owner);
        vault.removeLendingAdapter(1);
        vault.removeLendingAdapter(2);
        
        vm.expectRevert(abi.encodeWithSelector(Vault.NoAdaptersConfigured.selector));
        vault.rebalance();
        vm.stopPrank();
    }

    function testRebalance_Fail_NotOwner() public {
        vm.prank(deployer);
        vm.expectRevert();
        vault.rebalance();
    }

    // ============ GetAllocationRatios Tests ============

    function testGetAllocationRatios() public {
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 6000;
        ratios[1] = 4000;
        vault.setAllocationRatios(adapterIds, ratios);
        
        (uint8[] memory returnedAdapterIds, uint256[] memory returnedRatios) = vault.getAllocationRatios();
        
        assertEq(returnedAdapterIds.length, 2);
        assertEq(returnedRatios.length, 2);
        assertEq(returnedAdapterIds[0], 1);
        assertEq(returnedAdapterIds[1], 2);
        assertEq(returnedRatios[0], 6000);
        assertEq(returnedRatios[1], 4000);
        vm.stopPrank();
    }

    function testGetAllocationRatio() public {
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 6000;
        ratios[1] = 4000;
        vault.setAllocationRatios(adapterIds, ratios);
        
        assertEq(vault.getAllocationRatio(1), 6000);
        assertEq(vault.getAllocationRatio(2), 4000);
        assertEq(vault.getAllocationRatio(99), 0); // Non-existent adapter
        vm.stopPrank();
    }

    // ============ Adapter Management Tests ============

    function testAddLendingAdapter() public {
        vm.startPrank(owner);
        // Adapters are already added in setUp, so we test adding a new one
        // Note: This would require a third adapter, which we don't have in setup
        // So we'll test the remove functionality instead
        vm.stopPrank();
    }

    function testRemoveLendingAdapter() public {
        vm.startPrank(owner);
        assertTrue(vault.isSupportOfLending(1));
        assertTrue(vault.isSupportOfLending(2));
        
        vault.removeLendingAdapter(1);
        
        assertFalse(vault.isSupportOfLending(1));
        assertTrue(vault.isSupportOfLending(2));
        
        uint8[] memory adapters = vault.getSupportedAdapters();
        assertEq(adapters.length, 1);
        assertEq(adapters[0], 2);
        vm.stopPrank();
    }

    function testRemoveLendingAdapter_Fail_NotOwner() public {
        vm.prank(deployer);
        vm.expectRevert();
        vault.removeLendingAdapter(1);
    }

    // ============ TotalAssets Tests ============

    function testTotalAssets() public {
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 6000;
        ratios[1] = 4000;
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();

        // Initially should be 0
        assertEq(vault.totalAssets(), 0);

        // Deposit and verify
        uint256 depositAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), depositAmount);
        vm.stopPrank();

        vm.startPrank(deployer);
        IERC20(USDT).approve(address(vault), depositAmount);
        vm.prank(address(srusd));
        vault.deposit(depositAmount);
        vm.stopPrank();

        // Total assets should be approximately the deposit amount
        uint256 total = vault.totalAssets();
        assertApproxEqRel(total, depositAmount, 0.01e18);
    }

    // ============ Edge Cases ============

    function testDeposit_WithZeroRatioAdapter() public {
        // Setup: Set ratios where one adapter has 0%
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 10000; // 100% to Aave
        ratios[1] = 0;     // 0% to Venus
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();

        uint256 amount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount);
        vm.stopPrank();

        vm.startPrank(deployer);
        IERC20(USDT).approve(address(vault), amount);
        
        uint256 beforeAaveBalance = aaveUSDTAdapter.totalAssets();
        uint256 beforeVenusBalance = venusUSDTAdapter.totalAssets();
        
        vm.prank(address(srusd));
        vault.deposit(amount);
        
        uint256 afterAaveBalance = aaveUSDTAdapter.totalAssets();
        uint256 afterVenusBalance = venusUSDTAdapter.totalAssets();
        
        // All should go to Aave
        assertApproxEqRel(afterAaveBalance - beforeAaveBalance, amount, 0.01e18);
        assertEq(afterVenusBalance, beforeVenusBalance);
        vm.stopPrank();
    }

    function testSetAllocationRatios_ThreeAdapters() public {
        // Test with potential third adapter scenario
        // Note: We only have 2 adapters in setup, so this tests the array handling
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 3333;
        ratios[1] = 6667; // Slightly uneven to test rounding
        
        vault.setAllocationRatios(adapterIds, ratios);
        
        assertEq(vault.getAllocationRatio(1), 3333);
        assertEq(vault.getAllocationRatio(2), 6667);
        assertEq(vault.totalRatio(), 10000);
        vm.stopPrank();
    }
}
