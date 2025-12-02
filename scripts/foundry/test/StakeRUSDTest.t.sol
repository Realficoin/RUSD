// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {console} from "forge-std/console.sol";
import "./BaseTest.t.sol";
import {MockLendingAdapter} from "../mock/MockLendingAdapter.sol";
import {Vault} from "../../../contracts/Vault.sol";

contract StakeRUSDTest is BaseTest {
    
    MockLendingAdapter mockAdapter;
    uint8 constant MOCK_ADAPTER_ID = 10;

    function setUp() public {
        setUpTest();
        
        // Setup allocation ratios for vault using existing adapters for general tests
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1; // Aave
        adapterIds[1] = 2; // Venus
        
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 6000; // 60%
        ratios[1] = 4000; // 40%
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();

        // Deploy and setup MockAdapter for specific tests (but don't add it yet)
        mockAdapter = new MockLendingAdapter(USDT);
    }

    function testStakeRUSD() public {
        uint256 mintAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        // 1. Mint RUSD first
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        assertEq(rusd.balanceOf(deployer), mintAmount);
        
        // 2. Stake RUSD
        uint256 beforeStakeRUSD = srusd.balanceOf(deployer);
        IERC20(address(rusd)).approve(address(srusd), mintAmount);
        srusd.deposit(mintAmount, deployer);
        
        assertEq(srusd.balanceOf(deployer), beforeStakeRUSD + mintAmount);
        assertEq(rusd.balanceOf(address(srusd)), mintAmount); // RUSD should be in sRUSD contract
        vm.stopPrank();
    }

    function testStakeRUSD_MultipleDeposits() public {
        uint256 firstDeposit = 10 * 1e18;
        uint256 secondDeposit = 100 * 1e18;
        uint256 totalDeposit = firstDeposit + secondDeposit;

        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), totalDeposit);
        vm.stopPrank();

        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), totalDeposit);
        market.mint(address(USDT), totalDeposit);
        assertEq(rusd.balanceOf(deployer), totalDeposit);

        IERC20(address(rusd)).approve(address(srusd), totalDeposit);
        uint256 sharesBefore = srusd.balanceOf(deployer);

        uint256 firstShares = srusd.deposit(firstDeposit, deployer);
        assertEq(firstShares, firstDeposit);
        assertEq(srusd.balanceOf(deployer), sharesBefore + firstDeposit);
        vm.warp(block.timestamp + 1 days);
        uint256 secondShares = srusd.deposit(secondDeposit, deployer);
        assertNotEq(secondShares, secondDeposit);
        vm.stopPrank();
    }


    function testUnstakeRUSD_FullFlow() public {
        uint256 mintAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        // Mint & Stake
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        IERC20(address(rusd)).approve(address(srusd), mintAmount);
        srusd.deposit(mintAmount, deployer);
        vm.stopPrank();

        // Redeem
        vm.startPrank(deployer);
        uint256 redeemAmount = mintAmount;
        uint256 expectedAssets = srusd.convertToAssets(redeemAmount);
        srusd.redeem(redeemAmount, deployer, deployer);
        
        // Check pending redeem
        (uint256 assets, uint256 shares, address receiver, uint256 readyAt, address assetAddress) = srusd.pendingRedeems(deployer);
        // Assets after redeem fee (0.01% by default)
        uint256 expectedAssetsAfterRedeemFee = expectedAssets - (expectedAssets * 1) / 10000;
        assertApproxEqRel(assets, expectedAssetsAfterRedeemFee, 0.01e18, "Pending assets should account for redeem fee");
        assertEq(shares, redeemAmount);
        assertEq(receiver, deployer);
        assertTrue(readyAt > block.timestamp);
        assertEq(assetAddress, address(rusd));
        
        // Try to claim too early
        vm.expectRevert();
        srusd.claimRedeem(deployer);

        // Wait for delay (1 week default)
        vm.warp(readyAt);

        uint256 beforeRusd = rusd.balanceOf(deployer);
        srusd.claimRedeem(deployer);
        uint256 afterRusd = rusd.balanceOf(deployer);

        assertApproxEqRel(afterRusd - beforeRusd, expectedAssetsAfterRedeemFee, 0.01e18, "Should receive assets after redeem fee");
        vm.stopPrank();
    }

    function testUnstakeRUSD_WithYield_TriggerWithdrawRUSD() public {
        // This test simulates a scenario where sRUSD price increases (yield)
        // AND sRUSDVault doesn't have enough RUSD buffer, forcing it to ask Market to withdraw/mint.

        // 1. Switch to Mock Adapter to control totalAssets
        vm.startPrank(owner);
        vault.addLendingAdapter(MOCK_ADAPTER_ID, address(mockAdapter));
        
        uint8[] memory adapterIds = new uint8[](1);
        adapterIds[0] = MOCK_ADAPTER_ID;
        uint256[] memory ratios = new uint256[](1);
        ratios[0] = 10000; // 100% to Mock
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();

        // 2. User deposits
        uint256 mintAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        IERC20(address(rusd)).approve(address(srusd), mintAmount);
        srusd.deposit(mintAmount, deployer);
        vm.stopPrank();

        // 3. Simulate Yield
        uint256 yieldAmount = 100 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(mockAdapter), yieldAmount);
        vm.stopPrank();
        
        vm.prank(address(vault)); 
        mockAdapter.setTotalAssets(mintAmount + yieldAmount);
    }

    function testStake_ValueCheck() public {
        uint256 mintAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        
        IERC20(address(rusd)).approve(address(srusd), mintAmount);
        srusd.deposit(mintAmount, deployer);
        
        uint256 assets = srusd.convertToAssets(1000 * 1e18);
        console.log("Assets for 1000 shares:", assets);
        
        vm.stopPrank();
    }

    function testSetFunctions() public {
        vm.startPrank(owner);
        srusd.setMinRedeemDelay(1 days);
        assertEq(srusd.minRedeemDelay(), 1 days);

        srusd.setRedeemFee(500, address(deployer));
        assertEq(srusd.redeemFeeBps(), 500);
        assertEq(srusd.redeemFeeRecipient(), address(deployer));
        
        vm.expectRevert();
        srusd.setRedeemFee(10001, address(deployer)); // > 100%
        
        // Test performance fee configuration
        address performanceFeeRecipient = address(0x999);
        srusd.setPerformanceFee(2000, performanceFeeRecipient);
        assertEq(srusd.performanceFeeBps(), 2000);
        assertEq(srusd.performanceFeeRecipient(), performanceFeeRecipient);
        
        vm.expectRevert();
        srusd.setPerformanceFee(10001, performanceFeeRecipient); // > 100%
        
        vm.expectRevert();
        srusd.setPerformanceFee(2000, address(0)); // Invalid zero address
        vm.stopPrank();
    }

    function testStake_NoDilutionAfterYield() public {
        // 1. Setup Mock Adapter
        vm.startPrank(owner);
        vault.addLendingAdapter(MOCK_ADAPTER_ID, address(mockAdapter));
        
        uint8[] memory adapterIds = new uint8[](3);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        adapterIds[2] = MOCK_ADAPTER_ID;
        uint256[] memory ratios = new uint256[](3);
        ratios[0] = 0;
        ratios[1] = 0;
        ratios[2] = 10000; 
        vault.setAllocationRatios(adapterIds, ratios);
        vm.stopPrank();

        assertEq(vault.adapterRatios(1), 0);
        assertEq(vault.adapterRatios(2), 0);
        assertEq(vault.adapterRatios(MOCK_ADAPTER_ID), 10000);

        // 2. User 1 deposits
        uint256 mintAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        IERC20(address(rusd)).approve(address(srusd), mintAmount);
        srusd.deposit(mintAmount, deployer);
        vm.stopPrank();

        // 3. Yield happens (10%)
        uint256 yieldAmount = 100 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(mockAdapter), yieldAmount);
        vm.stopPrank();
        
        vm.prank(address(vault)); 
        mockAdapter.setTotalAssets(mintAmount + yieldAmount);

        // User 1 should have 1000 shares worth 1080 RUSD (Principal + 80% of Yield due to 20% performance fee)
        uint256 assets1 = srusd.convertToAssets(mintAmount);
        uint256 expectedAssets1 = mintAmount + (yieldAmount * 8000) / 10000; // 80% of yield
        assertApproxEqRel(assets1, expectedAssets1, 0.01e18, "User 1 should receive 80% of yield after performance fee");

        // 4. User 2 deposits 1000 RUSD
        address user2 = address(0x2);
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(user2, mintAmount);
        vm.stopPrank();

        vm.startPrank(user2);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount); 
        
        IERC20(address(rusd)).approve(address(srusd), mintAmount);
        uint256 shares2 = srusd.deposit(mintAmount, user2);
        vm.stopPrank();

        uint256 user2Assets = srusd.convertToAssets(shares2);
        assertApproxEqRel(user2Assets, mintAmount, 0.01e18, "User 2 should not lose value immediately");
        
        uint256 user1Assets = srusd.convertToAssets(mintAmount); // User 1 still holds 1000 shares
        uint256 expectedUser1Assets = mintAmount + (yieldAmount * 8000) / 10000; // 80% of yield after performance fee
        assertApproxEqRel(user1Assets, expectedUser1Assets, 0.01e18, "User 1 value should reflect 80% of yield after performance fee");
    }

    // NOTE: Admin fee functionality not implemented - tests commented out
    // function testClaimRedeem_AdminFee_NoYield() public {
    //     // Test that when there's no yield, admin gets nothing
    //     vm.startPrank(owner);
    //     address adminFeeRecipient = address(0x999);
    //     srusd.setAdminFeeRecipient(adminFeeRecipient);
    //     vm.stopPrank();

    //     // User deposits and stakes
    //     uint256 mintAmount = 1000 * 1e18;
    //     vm.startPrank(USDTWhale);
    //     IERC20(USDT).transfer(address(deployer), mintAmount);
    //     vm.stopPrank();
        
    //     vm.startPrank(deployer);
    //     IERC20(USDT).approve(address(market), mintAmount);
    //     market.mint(address(USDT), mintAmount);
    //     IERC20(address(rusd)).approve(address(srusd), mintAmount);
    //     srusd.deposit(mintAmount, deployer);
    //     vm.stopPrank();

    //     // User redeems
    //     vm.startPrank(deployer);
    //     uint256 redeemShares = mintAmount;
    //     srusd.redeem(redeemShares, deployer, deployer);
        
    //     (, , , uint256 readyAt, ) = srusd.pendingRedeems(deployer);
    //     vm.warp(readyAt);
    //     vm.stopPrank();

    //     // Claim redeem - no yield occurred
    //     vm.startPrank(deployer);
    //     uint256 adminBefore = rusd.balanceOf(adminFeeRecipient);
    //     uint256 userBefore = rusd.balanceOf(deployer);
        
    //     srusd.claimRedeem(deployer);
        
    //     uint256 adminAfter = rusd.balanceOf(adminFeeRecipient);
    //     uint256 userAfter = rusd.balanceOf(deployer);
    //     vm.stopPrank();

    //     // Admin should get nothing (no yield)
    //     assertEq(adminAfter, adminBefore, "Admin should get nothing when there's no yield");
        
    //     // User should get the original amount
    //     assertApproxEqRel(userAfter - userBefore, mintAmount, 0.01e18, "User should get original amount");
    // }

    // function testClaimRedeem_AdminFee_NoRecipient() public {
    //     // Test that when adminFeeRecipient is zero address, no fee is taken
    //     // Uses real chain environment with Aave/Venus adapters
    //     // Set admin fee recipient to zero
    //     vm.startPrank(owner);
    //     srusd.setAdminFeeRecipient(address(0));
    //     vm.stopPrank();

    //     // User deposits and stakes
    //     uint256 mintAmount = 1000 * 1e18;
    //     vm.startPrank(USDTWhale);
    //     IERC20(USDT).transfer(address(deployer), mintAmount);
    //     vm.stopPrank();
        
    //     vm.startPrank(deployer);
    //     IERC20(USDT).approve(address(market), mintAmount);
    //     market.mint(address(USDT), mintAmount);
    //     IERC20(address(rusd)).approve(address(srusd), mintAmount);
    //     srusd.deposit(mintAmount, deployer);
    //     srusd.redeem(mintAmount, deployer, deployer);
        
    //     (, , , uint256 readyAt, ) = srusd.pendingRedeems(deployer);
    //     vm.stopPrank();

    //     // Let time pass to accrue interest from real lending protocols
    //     // Use shorter time to avoid overflow in Aave's getReserveNormalizedIncome
    //     vm.warp(block.timestamp + 7 days); // 7 days for interest accrual
        
    //     // Wait for redeem delay
    //     vm.warp(readyAt);

    //     // Claim redeem - even with yield, admin should get nothing (no recipient set)
    //     vm.startPrank(deployer);
    //     uint256 userBefore = rusd.balanceOf(deployer);
        
    //     uint256 claimedAssets = srusd.claimRedeem(deployer);
        
    //     uint256 userAfter = rusd.balanceOf(deployer);
    //     vm.stopPrank();

    //     // User should get all assets (since no admin recipient)
    //     assertApproxEqRel(userAfter - userBefore, claimedAssets, 0.001e18, "User should get all assets when no admin recipient");
    //     assertGe(claimedAssets, mintAmount, "Should get at least original amount");
    // }

    // function testSetAdminFeeRecipient() public {
    //     address newAdmin = address(0x888);
        
    //     vm.startPrank(owner);
    //     srusd.setAdminFeeRecipient(newAdmin);
    //     assertEq(srusd.adminFeeRecipient(), newAdmin);
    //     vm.stopPrank();

    //     // Non-owner should not be able to set
    //     vm.startPrank(deployer);
    //     vm.expectRevert();
    //     srusd.setAdminFeeRecipient(address(0x777));
    //     vm.stopPrank();
    // }

    function testRedeemSRUSD_CompleteFlow_WithYield() public {
        // Complete sRUSD redemption flow test, simulating fork chain environment to generate yield
        
        uint256 mintAmount = 10000 * 1e18; // Use larger amount to generate noticeable yield in fork environment
        
        // 1. Prepare USDT and mint RUSD
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        uint256 rusdBalanceAfterMint = rusd.balanceOf(deployer);
        assertEq(rusdBalanceAfterMint, mintAmount, "Should mint correct amount of RUSD");
        vm.stopPrank();
        
        // 2. Deposit RUSD into sRUSD vault to receive sRUSD shares
        vm.startPrank(deployer);
        IERC20(address(rusd)).approve(address(srusd), mintAmount);
        uint256 sharesReceived = srusd.deposit(mintAmount, deployer);
        uint256 srusdBalanceAfterDeposit = srusd.balanceOf(deployer);
        assertEq(srusdBalanceAfterDeposit, sharesReceived, "Should receive sRUSD shares");
        assertEq(rusd.balanceOf(deployer), 0, "RUSD should be transferred to sRUSD vault");
        assertEq(rusd.balanceOf(address(srusd)), mintAmount, "sRUSD vault should hold RUSD");
        vm.stopPrank();
        
        // Record initial state
        uint256 initialTotalAssets = srusd.totalAssets();
        uint256 initialShares = srusdBalanceAfterDeposit;
        
        // 3. Simulate 7 days time passage to generate real yield from Aave/Venus on fork chain
        uint256 timestampBeforeWarp = block.timestamp;
        vm.warp(block.timestamp + 7 days);
        uint256 timestampAfterWarp = block.timestamp;
        assertEq(timestampAfterWarp - timestampBeforeWarp, 7 days, "Time should advance 7 days");
        
        // 4. Verify yield generation: sRUSD asset value should increase
        uint256 totalAssetsAfterYield = srusd.totalAssets();
        uint256 assetsValueAfterYield = srusd.convertToAssets(initialShares);
        console.log("Initial total assets:", initialTotalAssets);
        console.log("Total assets after 7 days:", totalAssetsAfterYield);
        console.log("User shares value after 7 days:", assetsValueAfterYield);
        
        // In fork environment, totalAssets should increase due to real lending protocol generating yield
        assertGe(totalAssetsAfterYield, initialTotalAssets, "Total assets should increase after yield");
        assertGe(assetsValueAfterYield, mintAmount, "User's shares should be worth at least original amount");
        
        // 5. User initiates redemption
        vm.startPrank(deployer);
        uint256 redeemShares = initialShares; // Redeem all shares
        uint256 expectedAssets = srusd.convertToAssets(redeemShares);
        console.log("Expected assets to redeem:", expectedAssets);
        
        uint256 rusdBalanceBeforeRedeem = rusd.balanceOf(deployer);
        srusd.redeem(redeemShares, deployer, deployer);
        uint256 rusdBalanceAfterRedeem = rusd.balanceOf(deployer);
        
        // Verify shares are burned
        assertEq(srusd.balanceOf(deployer), 0, "sRUSD shares should be burned");
        assertEq(rusdBalanceAfterRedeem, rusdBalanceBeforeRedeem, "RUSD should not be transferred yet");
        
        // Verify pending redeem record
        // Expected assets after redeem fee (0.01% by default)
        uint256 redeemFeeBps = srusd.redeemFeeBps();
        uint256 expectedAssetsAfterRedeemFee = expectedAssets - (expectedAssets * redeemFeeBps) / 10000;
        (uint256 pendingAssets, uint256 pendingShares, address receiver, uint256 readyAt, address assetAddress) = srusd.pendingRedeems(deployer);
        assertApproxEqRel(pendingAssets, expectedAssetsAfterRedeemFee, 0.01e18, "Pending assets should match expected (after redeem fee)");
        assertEq(pendingShares, redeemShares, "Pending shares should match");
        assertEq(receiver, deployer, "Receiver should be correct");
        assertTrue(readyAt > block.timestamp, "ReadyAt should be in the future");
        assertEq(assetAddress, address(rusd), "Asset address should be RUSD");
        vm.stopPrank();
        
        // 6. Attempting to claim early should fail
        vm.startPrank(deployer);
        vm.expectRevert();
        srusd.claimRedeem(deployer);
        vm.stopPrank();
        
        // 7. Wait for redemption delay period (default 1 week)
        uint256 currentTime = block.timestamp;
        uint256 waitTime = readyAt - currentTime;
        if (waitTime > 0) {
            vm.warp(readyAt);
        }
        
        // 8. Verify it's ready to claim
        assertGe(block.timestamp, readyAt, "Should be past readyAt time");
        
        // 9. Claim redeemed RUSD
        vm.startPrank(deployer);
        uint256 rusdBalanceBeforeClaim = rusd.balanceOf(deployer);
        uint256 claimedAssets = srusd.claimRedeem(deployer);
        uint256 rusdBalanceAfterClaim = rusd.balanceOf(deployer);
        vm.stopPrank();
        
        // 10. Verify final state
        // Account for redeem fee (already calculated above)
        assertEq(rusdBalanceAfterClaim - rusdBalanceBeforeClaim, claimedAssets, "Should receive claimed assets");
        assertApproxEqRel(claimedAssets, expectedAssetsAfterRedeemFee, 0.01e18, "Claimed assets should match expected (after redeem fee)");
        assertGe(claimedAssets, mintAmount, "Should receive at least original amount (with yield)");
        
        // Verify pending redeem is cleared
        (uint256 assetsAfter, , , , ) = srusd.pendingRedeems(deployer);
        assertEq(assetsAfter, 0, "Pending redeem should be cleared");
        
        // Verify sRUSD balance is zero
        assertEq(srusd.balanceOf(deployer), 0, "sRUSD balance should be zero");
        
        // If there's yield, verify user received the yield
        if (claimedAssets > mintAmount) {
            uint256 yieldReceived = claimedAssets - mintAmount;
            console.log("Yield received:", yieldReceived);
            assertGt(yieldReceived, 0, "User should receive yield");
        }
        
        console.log("Final RUSD balance:", rusdBalanceAfterClaim);
        console.log("Original mint amount:", mintAmount);
        console.log("Claimed assets:", claimedAssets);
    }

    // ============ Performance Fee Tests ============

    function testPerformanceFee_PriceGrowthLowerThanYield() public {
        // Setup allocation ratios to use Aave (100% to Aave for this test)
        vm.startPrank(owner);
        uint8[] memory adapterIds = new uint8[](2);
        adapterIds[0] = 1; // Aave
        adapterIds[1] = 2; // Venus
        uint256[] memory ratios = new uint256[](2);
        ratios[0] = 10000; // 100% to Aave
        ratios[1] = 0;     // 0% to Venus
        vault.setAllocationRatios(adapterIds, ratios);
        
        // Set performance fee recipient and disable redeem fee for clarity in this test
        address performanceFeeRecipient = address(0x999);
        srusd.setPerformanceFee(2000, performanceFeeRecipient); // 20%
        srusd.setRedeemFee(0, address(0));
        vm.stopPrank();

        // 1. Deposit large amount of USDT to generate meaningful yield
        uint256 mintAmount = 100000 * 1e18; // 100,000 USDT for better yield visibility
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        
        // 2. Stake RUSD into sRUSD vault
        IERC20(address(rusd)).approve(address(srusd), mintAmount);
        uint256 sharesReceived = srusd.deposit(mintAmount, deployer);
        vm.stopPrank();

        // Record initial state
        uint256 initialAssets = srusd.convertToAssets(sharesReceived);
        uint256 initialMarketAssets = market.totalAssets();
        console.log("Initial assets:", initialAssets);
        console.log("Initial market total assets:", initialMarketAssets);

        // 3. Simulate 7 days time passage to generate real yield from Aave on fork chain
        uint256 timestampBeforeWarp = block.timestamp;
        vm.warp(block.timestamp + 7 days);
        uint256 timestampAfterWarp = block.timestamp;
        assertEq(timestampAfterWarp - timestampBeforeWarp, 7 days, "Time should advance 7 days");

        // 4. Check actual yield generated
        uint256 finalMarketAssets = market.totalAssets();
        uint256 actualYield = finalMarketAssets > initialMarketAssets 
            ? finalMarketAssets - initialMarketAssets 
            : 0;
        console.log("Actual yield after 7 days:", actualYield);
        console.log("Yield percentage:", (actualYield * 10000) / initialMarketAssets, "bps");

        // 5. Verify sRUSD price reflects only 80% of yield
        uint256 assetsAfterYield = srusd.convertToAssets(sharesReceived);
        console.log("Assets after yield (with performance fee):", assetsAfterYield);
        
        // Calculate what the assets would be without performance fee
        uint256 assetsWithoutPerformanceFee = initialAssets + actualYield;
        console.log("Assets without performance fee:", assetsWithoutPerformanceFee);
        
        // Calculate expected assets after 80% of yield (performance fee takes 20%)
        uint256 expectedAssetsAfterFee = initialAssets + (actualYield * 8000) / 10000;
        console.log("Expected assets after 80% of yield:", expectedAssetsAfterFee);
        
        // Verify sRUSD price reflects 80% of yield
        assertApproxEqRel(assetsAfterYield, expectedAssetsAfterFee, 0.01e18, 
            "sRUSD price should reflect 80% of yield after performance fee");
        
        // Verify price growth is lower than full yield
        assertLt(assetsAfterYield, assetsWithoutPerformanceFee, 
            "sRUSD price should be lower than full yield value");
        
        // Verify that yield was actually generated (skip test if no yield in test environment)
        if (actualYield > 0) {
            uint256 performanceFeeOnYield = actualYield - (assetsAfterYield - initialAssets);
            console.log("Performance fee on yield:", performanceFeeOnYield);
            assertApproxEqRel(performanceFeeOnYield, (actualYield * 2000) / 10000, 0.1e18,
                "Performance fee should be approximately 20% of yield");
        } else {
            console.log("WARNING: No yield generated in test environment, test may be less meaningful");
        }

        // 6. Redeem to verify actual funds distribution matches expectations
        vm.startPrank(deployer);
        uint256 userBeforeRedeem = rusd.balanceOf(deployer);
        uint256 performanceFeeRecipientBefore = rusd.balanceOf(performanceFeeRecipient);
        uint256 redeemValue = srusd.redeem(sharesReceived, deployer, deployer);
        (, , , uint256 readyAt, ) = srusd.pendingRedeems(deployer);
        if (readyAt > block.timestamp) {
            vm.warp(readyAt);
        }
        console.log("Redeem Value", sharesReceived, redeemValue);
        uint256 claimedAssets = srusd.claimRedeem(deployer);
        uint256 userAfterRedeem = rusd.balanceOf(deployer);
        uint256 performanceFeeRecipientAfter = rusd.balanceOf(performanceFeeRecipient);
        vm.stopPrank();

        // User should receive assetsAfterYield (since redeem fee disabled for this test)
        assertApproxEqRel(claimedAssets, assetsAfterYield, 0.01e18, "Claimed assets should match sRUSD value after fee");
        assertApproxEqRel(userAfterRedeem - userBeforeRedeem, assetsAfterYield, 0.01e18, "User balance should increase by claimed assets");

        // Performance fee recipient should receive the difference between full yield and user portion (20% of yield)
        uint256 performanceFeeCollected = performanceFeeRecipientAfter - performanceFeeRecipientBefore;
        if (actualYield > 0) {
            uint256 expectedPerformanceFee = assetsWithoutPerformanceFee - assetsAfterYield;
            assertApproxEqRel(performanceFeeCollected, expectedPerformanceFee, 0.1e18, "Performance fee recipient should receive 20% of yield");
        } else {
            assertEq(performanceFeeCollected, 0, "No performance fee should be collected without yield");
        }
    }

    function testPerformanceFee_CollectedOnRedeem() public {
        // Setup Mock Adapter
        vm.startPrank(owner);
        vault.addLendingAdapter(MOCK_ADAPTER_ID, address(mockAdapter));
        
        uint8[] memory adapterIds = new uint8[](3);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        adapterIds[2] = MOCK_ADAPTER_ID;
        uint256[] memory ratios = new uint256[](3);
        ratios[0] = 0;
        ratios[1] = 0;
        ratios[2] = 10000;
        vault.setAllocationRatios(adapterIds, ratios);
        
        // Set performance fee recipient
        address performanceFeeRecipient = address(0x999);
        srusd.setPerformanceFee(2000, performanceFeeRecipient); // 20%
        srusd.setRedeemFee(0, address(0)); // Disable redeem fee for this test
        vm.stopPrank();

        // 1. User deposits
        uint256 mintAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        IERC20(address(rusd)).approve(address(srusd), mintAmount);
        srusd.deposit(mintAmount, deployer);
        vm.stopPrank();

        // 2. Generate yield (10%)
        uint256 yieldAmount = 100 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(mockAdapter), yieldAmount);
        vm.stopPrank();
        
        vm.prank(address(vault)); 
        mockAdapter.setTotalAssets(mintAmount + yieldAmount);

        // 3. Calculate expected values
        // Actual assets total = sRUSDVault balance + equity (full yield)
        uint256 srusdVaultBalance = rusd.balanceOf(address(srusd));
        uint256 equity = (mintAmount + yieldAmount) - mintAmount; // yieldAmount
        uint256 actualAssetsTotal = srusdVaultBalance + equity; // Full yield included
        
        // Assets after performance fee = what user should receive (80% of yield reflected in price)
        uint256 assetsAfterPerformanceFee = srusd.convertToAssets(mintAmount);
        
        // Performance fee = difference between actual assets and user-receivable assets
        // This represents the 20% of yield that goes to performance fee recipient
        uint256 shares = mintAmount;
        uint256 supply = srusd.totalSupply();
        uint256 actualAssets = 0;
        if (supply > 0 && actualAssetsTotal > 0) {
            actualAssets = (shares * actualAssetsTotal) / supply;
        }
        uint256 expectedPerformanceFee = actualAssets > assetsAfterPerformanceFee 
            ? actualAssets - assetsAfterPerformanceFee 
            : 0;

        // 4. Redeem
        vm.startPrank(deployer);
        uint256 performanceFeeRecipientBefore = rusd.balanceOf(performanceFeeRecipient);
        srusd.redeem(mintAmount, deployer, deployer);
        uint256 performanceFeeRecipientAfter = rusd.balanceOf(performanceFeeRecipient);
        vm.stopPrank();

        // 5. Verify performance fee was collected
        uint256 performanceFeeCollected = performanceFeeRecipientAfter - performanceFeeRecipientBefore;
        if (expectedPerformanceFee > 0) {
            assertApproxEqRel(performanceFeeCollected, expectedPerformanceFee, 0.05e18,
                "Performance fee should be collected on redeem");
            assertGt(performanceFeeCollected, 0, "Performance fee should be greater than 0 when there's yield");
        }
    }

    function testPerformanceFee_NoFeeWhenNoYield() public {
        // Setup Mock Adapter
        vm.startPrank(owner);
        vault.addLendingAdapter(MOCK_ADAPTER_ID, address(mockAdapter));
        
        uint8[] memory adapterIds = new uint8[](3);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        adapterIds[2] = MOCK_ADAPTER_ID;
        uint256[] memory ratios = new uint256[](3);
        ratios[0] = 0;
        ratios[1] = 0;
        ratios[2] = 10000;
        vault.setAllocationRatios(adapterIds, ratios);
        
        // Set performance fee recipient
        address performanceFeeRecipient = address(0x999);
        srusd.setPerformanceFee(2000, performanceFeeRecipient); // 20%
        srusd.setRedeemFee(0, address(0)); // Disable redeem fee for this test
        vm.stopPrank();

        // 1. User deposits
        uint256 mintAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        IERC20(address(rusd)).approve(address(srusd), mintAmount);
        srusd.deposit(mintAmount, deployer);
        vm.stopPrank();

        // 2. No yield generated - totalAssets stays the same
        // Mock adapter already has mintAmount assets, no additional yield

        // 3. Redeem
        vm.startPrank(deployer);
        uint256 performanceFeeRecipientBefore = rusd.balanceOf(performanceFeeRecipient);
        srusd.redeem(mintAmount, deployer, deployer);
        uint256 performanceFeeRecipientAfter = rusd.balanceOf(performanceFeeRecipient);
        vm.stopPrank();

        // 4. Verify no performance fee was collected (no yield = no fee)
        uint256 performanceFeeCollected = performanceFeeRecipientAfter - performanceFeeRecipientBefore;
        assertEq(performanceFeeCollected, 0, "No performance fee should be collected when there's no yield");
    }

    function testPerformanceFee_UserGets80PercentOfYield() public {
        // Setup Mock Adapter
        vm.startPrank(owner);
        vault.addLendingAdapter(MOCK_ADAPTER_ID, address(mockAdapter));
        
        uint8[] memory adapterIds = new uint8[](3);
        adapterIds[0] = 1;
        adapterIds[1] = 2;
        adapterIds[2] = MOCK_ADAPTER_ID;
        uint256[] memory ratios = new uint256[](3);
        ratios[0] = 0;
        ratios[1] = 0;
        ratios[2] = 10000;
        vault.setAllocationRatios(adapterIds, ratios);
        
        // Set performance fee recipient
        address performanceFeeRecipient = address(0x999);
        srusd.setPerformanceFee(2000, performanceFeeRecipient); // 20%
        srusd.setRedeemFee(0, address(0)); // Disable redeem fee for this test
        vm.stopPrank();

        // 1. User deposits
        uint256 mintAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        IERC20(address(rusd)).approve(address(srusd), mintAmount);
        srusd.deposit(mintAmount, deployer);
        uint256 userBefore = rusd.balanceOf(deployer);
        vm.stopPrank();

        // 2. Generate yield (10%)
        uint256 yieldAmount = 100 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(mockAdapter), yieldAmount);
        vm.stopPrank();
        
        vm.prank(address(vault)); 
        mockAdapter.setTotalAssets(mintAmount + yieldAmount);

        // 3. Redeem after cooldown
        vm.startPrank(deployer);
        srusd.redeem(mintAmount, deployer, deployer);
        
        (, , , uint256 readyAt, ) = srusd.pendingRedeems(deployer);
        vm.warp(readyAt);
        
        srusd.claimRedeem(deployer);
        uint256 userAfter = rusd.balanceOf(deployer);
        vm.stopPrank();

        // 4. Verify user received 80% of yield
        uint256 userReceived = userAfter - userBefore;
        uint256 expectedUserAmount = mintAmount + (yieldAmount * 8000) / 10000; // Principal + 80% of yield
        assertApproxEqRel(userReceived, expectedUserAmount, 0.01e18,
            "User should receive principal + 80% of yield");
        assertGt(userReceived, mintAmount, "User should receive more than principal when there's yield");
    }
}
