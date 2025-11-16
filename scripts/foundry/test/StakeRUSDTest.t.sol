
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "./BaseTest.t.sol";

contract MarketTest is BaseTest {

    // This function is called before each unit test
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

     function testStakeRUSD() public {
        uint256 mintAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        vm.stopPrank();
        assertEq(rusd.balanceOf(deployer), mintAmount);
        vm.startPrank(deployer);

        uint256 beforeStakeRUSD = srusd.balanceOf(deployer);
        IERC20(address(rusd)).approve(address(srusd), mintAmount);
        srusd.deposit(mintAmount, deployer);
        assertEq(srusd.balanceOf(deployer), beforeStakeRUSD + mintAmount);
        console.log(srusd.balanceOf(deployer));
        vm.stopPrank();
     }

     function testUnstakeRUSD() public {
        uint256 mintAmount = 1000 * 1e18;
        vm.startPrank(USDTWhale);
        IERC20(USDT).transfer(address(deployer), mintAmount);
        vm.stopPrank();
        
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), mintAmount);
        market.mint(address(USDT), mintAmount);
        vm.stopPrank();
        assertEq(rusd.balanceOf(deployer), mintAmount);
        vm.startPrank(deployer);

        uint256 beforeStakeRUSD = srusd.balanceOf(deployer);
        IERC20(address(rusd)).approve(address(srusd), mintAmount);
        srusd.deposit(mintAmount, deployer);
        assertEq(srusd.balanceOf(deployer), beforeStakeRUSD + mintAmount);
        console.log(srusd.balanceOf(deployer));
        vm.stopPrank();

        vm.startPrank(deployer);

        srusd.redeem(mintAmount, deployer,deployer);
        //assertEq(srusd.balanceOf(deployer), 0);
        console.log(srusd.balanceOf(deployer));
        console.log(rusd.balanceOf(deployer));
        vm.stopPrank();
     }



    // function testStakeRUSDViaAAVE() public {
    //     uint256 amount = 1000*1_000_000_000_000_000_000;
    //     vm.startPrank(USDTWhale); 
    //     IERC20(USDT).transfer(address(deployer), amount);
    //     vm.stopPrank();
    //     vm.startPrank(deployer);
    //     IERC20(USDT).approve(address(market), amount);
    //     market.mint(address(USDT),amount);

    //     //check
    //     assertEq(rusd.balanceOf(deployer), amount);

    //     uint256 beforeStakeRUSD = srusd.balanceOf(deployer);
    //     IERC20(address(rusd)).approve(address(srusd), amount);
    //     //1 代表 aave
    //     srusd.deposit(amount, address(USDT), deployer, 1);
    //     //check
    //     assertEq(srusd.balanceOf(deployer), beforeStakeRUSD + amount);
    // }


    // function testUnStakeRUSDViaAAVE() public {

    //     uint256 amount = 1*1_000_000_000_000_000_000;
    //     vm.startPrank(USDTWhale); 
    //     IERC20(USDT).transfer(address(deployer), amount);
    //     vm.stopPrank();
    //     vm.startPrank(deployer);
    //     IERC20(USDT).approve(address(market), amount);
    //     market.mint(address(USDT),amount);

    //     //check
    //     assertEq(rusd.balanceOf(deployer), amount);

    //     uint256 beforeStakeRUSD = srusd.balanceOf(deployer);
    //     IERC20(address(rusd)).approve(address(srusd), amount);
    //     //1 代表 aave
    //     srusd.deposit(amount, address(USDT), deployer, 1);
    //     //check
    //     assertEq(srusd.balanceOf(deployer), beforeStakeRUSD + amount);


    //     uint256 beforeUSDTBalance = IERC20(USDT).balanceOf(deployer);
    //     //unstake
    //     uint256 beforeUnStakeRUSD = srusd.balanceOf(deployer);
    //     srusd.redeem(amount, address(USDT), deployer,deployer, 1);

    //     uint256 afterUSDTBalance = IERC20(USDT).balanceOf(deployer);

    //     //check
    //     assertEq(srusd.balanceOf(deployer), beforeUnStakeRUSD - amount);
    //     console.log(beforeUSDTBalance);
    //     console.log(afterUSDTBalance);
    //     console.log(afterUSDTBalance-beforeUSDTBalance);
    //     //check
    //     //assertEq(afterUSDTBalance, beforeUSDTBalance + amount);
    // }



    // function testStakeRUSDViaVenus() public {
    //     uint256 amount = 1000*1_000_000_000_000_000_000;
    //     vm.startPrank(USDTWhale); 
    //     IERC20(USDT).transfer(address(deployer), amount);
    //     vm.stopPrank();
    //     vm.startPrank(deployer);
    //     IERC20(USDT).approve(address(market), amount);
    //     market.mint(address(USDT),amount);

    //     //check
    //     assertEq(rusd.balanceOf(deployer), amount);

    //     uint256 beforeStakeRUSD = srusd.balanceOf(deployer);
    //     IERC20(address(rusd)).approve(address(srusd), amount);
    //     //2 代表 venus
    //     srusd.deposit(amount, address(USDT), deployer, 2);
    //     //check
    //     assertEq(srusd.balanceOf(deployer), beforeStakeRUSD + amount);
    // }


    // function testUnStakeRUSDViaVenus() public {
    //     uint256 amount = 1000*1_000_000_000_000_000_000;
    //     vm.startPrank(USDTWhale); 
    //     IERC20(USDT).transfer(address(deployer), amount);
    //     vm.stopPrank();
    //     vm.startPrank(deployer);
    //     IERC20(USDT).approve(address(market), amount);
    //     market.mint(address(USDT),amount);
    //     //check 
    //     assertEq(rusd.balanceOf(deployer), amount);

    //     uint256 beforeStakeRUSD = srusd.balanceOf(deployer);
    //     IERC20(address(rusd)).approve(address(srusd), amount);
    //     //2 代表 venus
    //     srusd.deposit(amount, address(USDT), deployer, 2);
    //     //check
    //     assertEq(srusd.balanceOf(deployer), beforeStakeRUSD + amount);
    //     //unstake
    //     uint256 beforeUSDTBalance = IERC20(USDT).balanceOf(deployer);

    //     uint256 beforeUnStakeRUSD = srusd.balanceOf(deployer);
    //     srusd.redeem(amount, address(USDT), deployer,deployer, 2);

    //      uint256 afterUSDTBalance = IERC20(USDT).balanceOf(deployer);
    //     //check
    //     assertEq(srusd.balanceOf(deployer), beforeUnStakeRUSD - amount);

    //      console.log(afterUSDTBalance-beforeUSDTBalance);
    // }



}