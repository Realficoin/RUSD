// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {console} from "forge-std/console.sol";
import "./BaseTest.t.sol";

contract MarketTest is BaseTest {
    function setUp() public {
        setUpTest();
        
        // Setup allocation ratios for vault
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1; // Aave
        adapterIds[1] = 2; // Venus
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 6000; // 60%
        ratios[1] = 4000; // 40%
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();
    }

    // ============ Mint Tests ============

    function testMintRUSDWillSucess() public {
        uint256 amount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), amount);

        uint256 beforeRusdBalance = rusd.balanceOf(deployer);
        uint256 beforeVaultBalance = vault.totalAssets();
        uint256 beforeAaveBalance = aaveUSDTAdapter.totalAssets();
        uint256 beforeVenusBalance = venusUSDTAdapter.totalAssets();
        
        market.mint(address(USDT), amount);
        
        uint256 afterRusdBalance = rusd.balanceOf(deployer);
        uint256 afterVaultBalance = vault.totalAssets();
        uint256 afterAaveBalance = aaveUSDTAdapter.totalAssets();
        uint256 afterVenusBalance = venusUSDTAdapter.totalAssets();
        
        // Verify RUSD minted
        assertEq(afterRusdBalance, beforeRusdBalance + amount);
        assertApproxEqRel(afterVaultBalance, beforeVaultBalance + amount,0.01e18);
        
        // Verify assets deposited to vault
        // assertApproxEqRel(afterVaultBalance - beforeVaultBalance, amount, 0.01e18);
        
        // Verify assets distributed according to ratios
        uint256 aaveIncrease = afterAaveBalance - beforeAaveBalance;
        uint256 venusIncrease = afterVenusBalance - beforeVenusBalance;
        
        assertApproxEqRel(aaveIncrease, amount * 6000 / 10000, 0.01e18);
        assertApproxEqRel(venusIncrease, amount * 4000 / 10000, 0.01e18);
        vm.stopPrank();
    }

    function testMintRUSD_MultipleTimes() public {
        uint256 amount1 = 500 * 1e18;
        uint256 amount2 = 300 * 1e18;
        
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount1 + amount2);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), amount1 + amount2);

        market.mint(address(USDT), amount1);
        uint256 balanceAfterFirst = rusd.balanceOf(deployer);
        assertEq(balanceAfterFirst, amount1);
        
        market.mint(address(USDT), amount2);
        uint256 balanceAfterSecond = rusd.balanceOf(deployer);
        assertEq(balanceAfterSecond, amount1 + amount2);
        vm.stopPrank();
    }

    function testMintRUSD_Fail_AssetNotActive() public {
        vm.startPrank(owner);
        config.pauseAsset(USDT);
        vm.stopPrank();

        uint256 amount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), amount);
        
        vm.expectRevert(abi.encodeWithSelector(Market.AssetNotActive.selector, USDT));
        market.mint(address(USDT), amount);
        vm.stopPrank();
    }

    function testMintRUSD_Fail_ExceedMaxSupply() public {
        uint256 amount = 2000000000000000000000000; // Exceeds maxSupply in BaseTest
        
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), amount);
        
        vm.expectRevert(
            abi.encodeWithSelector(
                Market.ExceedMaxSupply.selector,
                USDT,
                amount,
                1000000000000000000000000
            )
        );
        market.mint(address(USDT), amount);
        vm.stopPrank();
    }

    function testMintRUSD_Fail_InsufficientAllowance() public {
        uint256 amount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        // Don't approve
        vm.expectRevert();
        market.mint(address(USDT), amount);
        vm.stopPrank();
    }

    function testMintRUSD_Fail_InsufficientBalance() public {
        uint256 amount = 1000 * 1e18;
        vm.startPrank(address(0x1));
        // Don't have enough balance
        IERC20(USDT).approve(address(market), amount);
        vm.expectRevert();
        market.mint(address(USDT), amount);
        vm.stopPrank();
    }

    // ============ Redeem Tests ============

    function testRedeemRUSDWillSucess() public {
        // First mint some RUSD
        uint256 mintAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        vm.stopPrank();

        vm.warp(block.timestamp + 1 days);
        // Now redeem
        uint256 redeemAmount = 500 * 1e18;
        vm.startPrank(deployer);
        uint256 beforeRusdBalance = rusd.balanceOf(deployer);
        uint256 beforeUsdtBalance = IERC20(USDT).balanceOf(deployer);
        uint256 beforeVaultBalance = vault.totalAssets();
        uint256 beforeAaveBalance = aaveUSDTAdapter.totalAssets();
        uint256 beforeVenusBalance = venusUSDTAdapter.totalAssets();
        
        market.redeem(address(USDT), redeemAmount);
        
        uint256 afterRusdBalance = rusd.balanceOf(deployer);
        uint256 afterUsdtBalance = IERC20(USDT).balanceOf(deployer);
        uint256 afterVaultBalance = vault.totalAssets();
        uint256 afterAaveBalance = aaveUSDTAdapter.totalAssets();
        uint256 afterVenusBalance = venusUSDTAdapter.totalAssets();
        
        // Verify RUSD burned
        assertEq(beforeRusdBalance - afterRusdBalance, redeemAmount);
        
        // Verify USDT received
        assertApproxEqRel(afterUsdtBalance - beforeUsdtBalance, redeemAmount, 0.01e18);
        
        // Verify assets withdrawn from vault
        assertApproxEqRel(beforeVaultBalance - afterVaultBalance, redeemAmount, 0.01e18);
        
        // Verify assets withdrawn proportionally from adapters
        uint256 aaveDecrease = beforeAaveBalance - afterAaveBalance;
        uint256 venusDecrease = beforeVenusBalance - afterVenusBalance;
        
        assertApproxEqRel(aaveDecrease + venusDecrease, redeemAmount, 0.01e18);
        vm.stopPrank();
    }

    function testRedeemRUSD_FullAmount() public {
        // Mint
        uint256 amount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), amount);
        market.mint(address(USDT), amount);
        vm.stopPrank();

        // Redeem full amount
        vm.startPrank(deployer);
        uint256 beforeRusdBalance = rusd.balanceOf(deployer);
        uint256 beforeUsdtBalance = IERC20(USDT).balanceOf(deployer);
        
        market.redeem(address(USDT), amount);
        
        uint256 afterRusdBalance = rusd.balanceOf(deployer);
        uint256 afterUsdtBalance = IERC20(USDT).balanceOf(deployer);
        
        // Verify all RUSD burned
        assertEq(afterRusdBalance, 0);
        assertEq(beforeRusdBalance - afterRusdBalance, amount);
        
        // Verify USDT received (approximately, may have small differences due to fees)
        assertApproxEqRel(afterUsdtBalance - beforeUsdtBalance, amount, 0.01e18);
        vm.stopPrank();
    }

    function testRedeemRUSD_PartialAmount() public {
        // Mint
        uint256 mintAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        vm.stopPrank();

        // Redeem partial amount
        uint256 redeemAmount = 300 * 1e18;
        vm.startPrank(deployer);
        uint256 beforeRusdBalance = rusd.balanceOf(deployer);
        
        market.redeem(address(USDT), redeemAmount);
        
        uint256 afterRusdBalance = rusd.balanceOf(deployer);
        
        // Verify partial RUSD burned
        assertEq(beforeRusdBalance - afterRusdBalance, redeemAmount);
        assertEq(afterRusdBalance, mintAmount - redeemAmount);
        vm.stopPrank();
    }

    function testRedeemRUSD_Fail_AssetNotActive() public {
        // Mint first
        uint256 amount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), amount);
        market.mint(address(USDT), amount);
        vm.stopPrank();

        // Deactivate asset
        vm.startPrank(owner);
        config.pauseAsset(USDT);
        vm.stopPrank();

        // Try to redeem
        vm.startPrank(deployer);
        vm.expectRevert(abi.encodeWithSelector(Market.AssetNotActive.selector, USDT));
        market.redeem(address(USDT), amount);
        vm.stopPrank();
    }

    function testRedeemRUSD_Fail_InsufficientBalance() public {
        uint256 amount = 1000 * 1e18;
        vm.startPrank(deployer);
        // Don't have RUSD
        vm.expectRevert(abi.encodeWithSelector(Market.InsufficientBalance.selector));
        market.redeem(address(USDT), amount);
        vm.stopPrank();
    }

    function testRedeemRUSD_Fail_InsufficientRUSDBalance() public {
        // Mint some RUSD
        uint256 mintAmount = 500 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        vm.stopPrank();

        // Try to redeem more than we have
        uint256 redeemAmount = 1000 * 1e18;
        vm.startPrank(deployer);
        vm.expectRevert(abi.encodeWithSelector(Market.InsufficientBalance.selector));
        market.redeem(address(USDT), redeemAmount);
        vm.stopPrank();
    }

    // ============ TotalAssets Tests ============

    function testTotalAssets() public {
        // Initially should be 0 or small
        uint256 initialTotal = market.totalAssets();
        
        // Mint some assets
        uint256 amount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), amount);
        market.mint(address(USDT), amount);
        vm.stopPrank();

        // Total assets should increase
        uint256 afterTotal = market.totalAssets();
        assertApproxEqRel(afterTotal - initialTotal, amount, 0.01e18);
    }

    function testTotalAssets_AfterRedeem() public {
        // Mint
        uint256 mintAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        vm.stopPrank();

        uint256 totalAfterMint = market.totalAssets();
        assertApproxEqRel(totalAfterMint, mintAmount, 0.01e18);

        // Redeem
        uint256 redeemAmount = 300 * 1e18;
        vm.startPrank(deployer);
        market.redeem(address(USDT), redeemAmount);
        vm.stopPrank();

        uint256 totalAfterRedeem = market.totalAssets();
        assertApproxEqRel(totalAfterRedeem, mintAmount - redeemAmount, 0.01e18);
    }

    // ============ Integration Tests ============

    function testMintAndRedeem_CompleteFlow() public {
        uint256 amount = 1000 * 1e18;
        
        // Step 1: Mint
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), amount);
        
        uint256 beforeRusd = rusd.balanceOf(deployer);
        uint256 beforeUsdt = IERC20(USDT).balanceOf(deployer);
        
        market.mint(address(USDT), amount);
        
        uint256 afterRusd = rusd.balanceOf(deployer);
        uint256 afterUsdt = IERC20(USDT).balanceOf(deployer);
        
        assertEq(afterRusd - beforeRusd, amount);
        assertEq(beforeUsdt - afterUsdt, amount);
        
        // Step 2: Redeem
        uint256 redeemAmount = amount / 2;
        uint256 beforeRusd2 = rusd.balanceOf(deployer);
        uint256 beforeUsdt2 = IERC20(USDT).balanceOf(deployer);
        
        market.redeem(address(USDT), redeemAmount);
        
        uint256 afterRusd2 = rusd.balanceOf(deployer);
        uint256 afterUsdt2 = IERC20(USDT).balanceOf(deployer);
        
        assertEq(beforeRusd2 - afterRusd2, redeemAmount);
        assertApproxEqRel(afterUsdt2 - beforeUsdt2, redeemAmount, 0.01e18);
        
        // Step 3: Redeem remaining
        uint256 remaining = afterRusd2;
        uint256 beforeRusd3 = rusd.balanceOf(deployer);
        uint256 beforeUsdt3 = IERC20(USDT).balanceOf(deployer);
        
        market.redeem(address(USDT), remaining);
        
        uint256 afterRusd3 = rusd.balanceOf(deployer);
        uint256 afterUsdt3 = IERC20(USDT).balanceOf(deployer);
        
        assertEq(afterRusd3, 0);
        assertApproxEqRel(afterUsdt3 - beforeUsdt3, remaining, 0.01e18);
        vm.stopPrank();
    }

    function testMintAndRedeem_WithRatioChange() public {
        // Mint with initial ratios (60/40)
        uint256 amount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), amount);
        market.mint(address(USDT), amount);
        vm.stopPrank();

        // Change ratios to 50/50
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 5000;
        ratios[1] = 5000;
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();

        // Mint more with new ratios
        uint256 amount2 = 500 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount2);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), amount2);
        market.mint(address(USDT), amount2);
        vm.stopPrank();

        // Verify total assets
        uint256 total = market.totalAssets();
        assertApproxEqRel(total, amount + amount2, 0.01e18);
    }

    // ============ Event Tests ============

    function testMint_EmitsEvent() public {
        uint256 amount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), amount);
        
        vm.expectEmit(true, true, false, true);
        emit Market.Mint(deployer, USDT, amount, amount);
        
        market.mint(address(USDT), amount);
        vm.stopPrank();
    }

    function testRedeem_EmitsEvent() public {
        // Mint first
        uint256 amount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), amount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), amount);
        market.mint(address(USDT), amount);
        
        // Redeem
        uint256 redeemAmount = 500 * 1e18;
        vm.expectEmit(true, true, false, true);
        emit Market.Redeem(deployer, USDT, redeemAmount, redeemAmount);
        
        market.redeem(address(USDT), redeemAmount);
        vm.stopPrank();
    }
}