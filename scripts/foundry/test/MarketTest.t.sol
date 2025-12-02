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
        ratios[0] = 5000; // 50%
        ratios[1] = 5000; // 50%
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
        
        // Verify assets distributed according to ratios (50/50 as set in setUp)
        uint256 aaveIncrease = afterAaveBalance - beforeAaveBalance;
        uint256 venusIncrease = afterVenusBalance - beforeVenusBalance;
        
        assertApproxEqRel(aaveIncrease, amount * 5000 / 10000, 0.01e18);
        assertApproxEqRel(venusIncrease, amount * 5000 / 10000, 0.01e18);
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
        // Ensure deployer has no USDT balance
        vm.startPrank(deployer);
        uint256 deployerBalance = IERC20(USDT).balanceOf(deployer);
        if (deployerBalance > 0) {
            // Transfer any existing balance away
            IERC20(USDT).transfer(address(0xdead), deployerBalance);
        }
        vm.stopPrank();
        
        vm.startPrank(deployer);
        // Don't have enough balance - deployer has 0 USDT
        IERC20(USDT).approve(address(market), amount);
        // safeTransferFrom will revert if balance is insufficient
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
        uint256 redeemAmount = 1000 * 1e18;
        vm.startPrank(deployer);
        uint256 beforeRusdBalance = rusd.balanceOf(deployer);
        uint256 beforeUsdtBalance = IERC20(USDT).balanceOf(deployer);
        uint256 beforeVaultBalance = vault.totalAssets();
        uint256 beforeTreasuryBalance = IERC20(USDT).balanceOf(address(treasury));
        
        // Create pending redeem (assets are transferred to Treasury immediately)
        market.redeem(address(USDT), redeemAmount);
        
        uint256 afterRusdBalance = rusd.balanceOf(deployer);
        uint256 afterVaultBalance = vault.totalAssets();
        uint256 afterTreasuryBalance = IERC20(USDT).balanceOf(address(treasury));
        
        // Verify RUSD burned immediately
        assertEq(beforeRusdBalance - afterRusdBalance, redeemAmount);
        
        // Verify USDT not received yet (pending in Treasury)
        assertEq(IERC20(USDT).balanceOf(deployer), beforeUsdtBalance);
        
        // Verify assets withdrawn from vault immediately
        assertApproxEqRel(beforeVaultBalance - afterVaultBalance, redeemAmount, 0.01e18);
        
        // Verify assets transferred to Treasury
        assertApproxEqRel(afterTreasuryBalance - beforeTreasuryBalance, redeemAmount, 0.01e18);
        
        // Skip time to pass cooldown period (1 week default)
        vm.warp(block.timestamp + 1 weeks + 1);
        
        // Now claim the redeem
        uint256 beforeUsdtBalance2 = IERC20(USDT).balanceOf(deployer);
        uint256 beforeTreasuryBalance2 = IERC20(USDT).balanceOf(address(treasury));
        
        market.claimRedeem(deployer);
        
        uint256 afterUsdtBalance = IERC20(USDT).balanceOf(deployer);
        uint256 afterTreasuryBalance2 = IERC20(USDT).balanceOf(address(treasury));
        
        // Verify USDT received
        assertApproxEqRel(afterUsdtBalance - beforeUsdtBalance2, redeemAmount, 0.01e18);
        
        // Verify assets transferred from Treasury
        assertApproxEqRel(beforeTreasuryBalance2 - afterTreasuryBalance2, redeemAmount, 0.01e18);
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

        // Wait a bit to ensure vault has processed the deposit
        vm.warp(block.timestamp + 1 days);

        // Redeem full amount
        vm.startPrank(deployer);
        uint256 beforeRusdBalance = rusd.balanceOf(deployer);
        uint256 beforeUsdtBalance = IERC20(USDT).balanceOf(deployer);
        
        // Check vault has assets before redeeming
        uint256 vaultAssets = vault.totalAssets();
        assertGt(vaultAssets, 0, "Vault should have assets");
        
        market.redeem(address(USDT), amount);
        
        uint256 afterRusdBalance = rusd.balanceOf(deployer);
        
        // Verify all RUSD burned immediately
        assertEq(afterRusdBalance, 0);
        assertEq(beforeRusdBalance - afterRusdBalance, amount);
        
        // Verify USDT not received yet (pending in Treasury)
        assertEq(IERC20(USDT).balanceOf(deployer), beforeUsdtBalance);
        
        // Verify pending redeem exists
        // Note: actualAmount may differ from amount due to vault withdrawal mechanics
        (uint256 pendingAssets, , , , ) = market.pendingRedeems(deployer);
        // Vault may return less than requested due to rounding or fees, but should be close
        assertGt(pendingAssets, 0, "Pending redeem should exist");
        assertApproxEqRel(pendingAssets, amount, 0.1e18, "Pending assets should be approximately equal to redeem amount");
        
        // Skip time to pass cooldown period
        vm.warp(block.timestamp + 1 weeks + 1);
        
        // Claim the redeem
        market.claimRedeem(deployer);
        
        uint256 afterUsdtBalance = IERC20(USDT).balanceOf(deployer);
        
        // Verify USDT received (approximately, may have small differences due to fees)
        // Use pendingAssets instead of amount since that's what was actually recorded
        assertApproxEqRel(afterUsdtBalance - beforeUsdtBalance, pendingAssets, 0.01e18);
        
        // Verify pending redeem is cleared
        (pendingAssets, , , , ) = market.pendingRedeems(deployer);
        assertEq(pendingAssets, 0);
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
        
        // Verify partial RUSD burned immediately
        assertEq(beforeRusdBalance - afterRusdBalance, redeemAmount);
        assertEq(afterRusdBalance, mintAmount - redeemAmount);
        
        // Skip time to pass cooldown period
        vm.warp(block.timestamp + 1 weeks + 1);
        
        // Claim the redeem
        uint256 beforeUsdtBalance = IERC20(USDT).balanceOf(deployer);
        market.claimRedeem(deployer);
        uint256 afterUsdtBalance = IERC20(USDT).balanceOf(deployer);
        
        // Verify USDT received
        assertApproxEqRel(afterUsdtBalance - beforeUsdtBalance, redeemAmount, 0.01e18);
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

    function testRedeemRUSD_Fail_PendingRedeemExists() public {
        // Mint some RUSD
        uint256 mintAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        
        // Create first pending redeem
        market.redeem(address(USDT), 500 * 1e18);
        
        // Try to create another pending redeem before claiming the first one
        vm.expectRevert(abi.encodeWithSelector(Treasury.PendingRedeemExists.selector, deployer));
        market.redeem(address(USDT), 300 * 1e18);
        vm.stopPrank();
    }

    function testRedeemRUSD_Fail_ClaimBeforeCooldown() public {
        // Mint some RUSD
        uint256 mintAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        
        // Create pending redeem
        market.redeem(address(USDT), 500 * 1e18);
        
        // Try to claim immediately (before cooldown)
        vm.expectRevert();
        market.claimRedeem(deployer);
        vm.stopPrank();
    }

    function testRedeemRUSD_Fail_NoPendingRedeem() public {
        vm.startPrank(deployer);
        // Try to claim when there's no pending redeem
        vm.expectRevert(abi.encodeWithSelector(Treasury.NoPendingRedeem.selector, deployer));
        market.claimRedeem(deployer);
        vm.stopPrank();
    }

    function testRedeemRUSD_WithCustomDelay() public {
        // Set custom delay
        vm.startPrank(owner);
        market.setMinRedeemDelay(2 days);
        vm.stopPrank();
        
        // Mint some RUSD
        uint256 mintAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        
        // Create pending redeem
        market.redeem(address(USDT), 500 * 1e18);
        
        // Try to claim after 1 day (should fail)
        vm.warp(block.timestamp + 1 days);
        vm.expectRevert();
        market.claimRedeem(deployer);
        
        // Skip to after 2 days (should succeed)
        vm.warp(block.timestamp + 1 days + 1);
        uint256 beforeUsdt = IERC20(USDT).balanceOf(deployer);
        market.claimRedeem(deployer);
        uint256 afterUsdt = IERC20(USDT).balanceOf(deployer);
        
        assertApproxEqRel(afterUsdt - beforeUsdt, 500 * 1e18, 0.01e18);
        vm.stopPrank();
    }

    function testRedeemRUSD_ClaimAfterCooldown() public {
        // Mint some RUSD
        uint256 mintAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        
        uint256 beforeRusd = rusd.balanceOf(deployer);
        uint256 beforeUsdt = IERC20(USDT).balanceOf(deployer);
        
        // Create pending redeem
        market.redeem(address(USDT), 500 * 1e18);
        
        uint256 afterRusd = rusd.balanceOf(deployer);
        
        // RUSD burned immediately
        assertEq(beforeRusd - afterRusd, 500 * 1e18);
        // USDT not received yet
        assertEq(IERC20(USDT).balanceOf(deployer), beforeUsdt);
        
        // Check pending redeem info
        uint256 redeemAmount = 500 * 1e18;
        uint256 redeemFeeBps = market.redeemFeeBps();
        uint256 expectedAssetsAfterFee = redeemAmount - (redeemAmount * redeemFeeBps) / 10000;
        (uint256 assets, uint256 shares, address receiver, uint256 readyAt, address assetAddress) = market.pendingRedeems(deployer);
        assertEq(assetAddress, address(USDT));
        assertApproxEqRel(assets, expectedAssetsAfterFee, 0.01e18, "Pending assets should account for redeem fee");
        assertEq(receiver, deployer);
        assertGt(readyAt, block.timestamp);
        
        // Skip time to pass cooldown period
        vm.warp(readyAt + 1);
        
        // Claim the redeem
        market.claimRedeem(deployer);
        
        uint256 afterUsdt = IERC20(USDT).balanceOf(deployer);
        assertApproxEqRel(afterUsdt - beforeUsdt, expectedAssetsAfterFee, 0.01e18, "Should receive assets after redeem fee");
        
        // Verify pending redeem is cleared
        (assets, , , , assetAddress) = market.pendingRedeems(deployer);
        assertEq(assetAddress, address(0));
        assertEq(assets, 0);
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

        // Redeem (creates pending, assets transferred to Treasury immediately)
        uint256 redeemAmount = 300 * 1e18;
        vm.startPrank(deployer);
        market.redeem(address(USDT), redeemAmount);
        vm.stopPrank();

        // Assets withdrawn from vault immediately (transferred to Treasury)
        uint256 totalAfterRedeemPending = market.totalAssets();
        assertApproxEqRel(totalAfterRedeemPending, mintAmount - redeemAmount, 0.01e18);
        
        // Skip time to pass cooldown period
        vm.warp(block.timestamp + 1 weeks + 1);
        
        // Claim the redeem (transfers from Treasury to user)
        vm.startPrank(deployer);
        market.claimRedeem(deployer);
        vm.stopPrank();

        // Total assets should remain the same (already withdrawn during redeem)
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
        
        // Step 2: Redeem (creates pending)
        uint256 redeemAmount = amount / 2;
        uint256 beforeRusd2 = rusd.balanceOf(deployer);
        uint256 beforeUsdt2 = IERC20(USDT).balanceOf(deployer);
        
        market.redeem(address(USDT), redeemAmount);
        
        uint256 afterRusd2 = rusd.balanceOf(deployer);
        
        assertEq(beforeRusd2 - afterRusd2, redeemAmount);
        // USDT not received yet
        assertEq(IERC20(USDT).balanceOf(deployer), beforeUsdt2);
        
        // Skip time to pass cooldown period
        vm.warp(block.timestamp + 1 weeks + 1);
        
        // Claim first redeem
        market.claimRedeem(deployer);
        uint256 afterUsdt2 = IERC20(USDT).balanceOf(deployer);
        assertApproxEqRel(afterUsdt2 - beforeUsdt2, redeemAmount, 0.01e18);
        
        // Step 3: Redeem remaining
        uint256 remaining = afterRusd2;
        uint256 beforeRusd3 = rusd.balanceOf(deployer);
        uint256 beforeUsdt3 = IERC20(USDT).balanceOf(deployer);
        
        market.redeem(address(USDT), remaining);
        
        uint256 afterRusd3 = rusd.balanceOf(deployer);
        
        assertEq(afterRusd3, 0);
        // USDT not received yet
        assertEq(IERC20(USDT).balanceOf(deployer), beforeUsdt3);
        
        // Skip time to pass cooldown period
        vm.warp(block.timestamp + 1 weeks + 1);
        
        // Claim second redeem
        market.claimRedeem(deployer);
        uint256 afterUsdt3 = IERC20(USDT).balanceOf(deployer);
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
        
        // Redeem - should emit RedeemPending event
        uint256 redeemAmount = 500 * 1e18;
        uint256 redeemFeeBps = market.redeemFeeBps();
        uint256 expectedAssetsAfterFee = redeemAmount - (redeemAmount * redeemFeeBps) / 10000;
        // Since minRedeemDelay is 0, readyAt will be block.timestamp + 1 hours
        uint256 currentTime = block.timestamp;
        vm.expectEmit(true, true, false, true);
        emit Market.RedeemPending(deployer, USDT, expectedAssetsAfterFee, redeemAmount, currentTime + 1 hours);
        
        market.redeem(address(USDT), redeemAmount);
        
        // Skip time to pass cooldown period
        vm.warp(block.timestamp + 1 hours + 1);
        
        // Claim - should emit RedeemClaimed event (now in Treasury)
        // Note: msg.sender in Treasury will be market address, not deployer
        vm.expectEmit(true, true, true, true);
        emit Treasury.RedeemClaimed(address(market), deployer, deployer, expectedAssetsAfterFee, redeemAmount);
        
        market.claimRedeem(deployer);
        vm.stopPrank();
    }
}