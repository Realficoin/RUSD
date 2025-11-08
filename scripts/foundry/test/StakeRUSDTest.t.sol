
// // SPDX-License-Identifier: MIT
// pragma solidity ^0.8.20;

// import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
// import "./BaseTest.t.sol";

// contract MarketTest is BaseTest {

//     // This function is called before each unit test
//     function setUp() public {
//         setUpTest();
//     }

//     function testStakeRUSDViaAAVE() public {
//         uint256 amount = 1000*1_000_000_000_000_000_000;
//         vm.startPrank(USDTWhale); 
//         IERC20(USDT).transfer(address(deployer), amount);
//         vm.stopPrank();
//         vm.startPrank(deployer);
//         IERC20(USDT).approve(address(market), amount);
//         market.mint(address(USDT),amount);

//         //check
//         assertEq(rusd.balanceOf(deployer), amount);

//         uint256 beforeStakeRUSD = srusd.balanceOf(deployer);
//         IERC20(address(rusd)).approve(address(srusd), amount);
//         //1 代表 aave
//         srusd.deposit(amount, address(USDT), deployer, 1);
//         //check
//         assertEq(srusd.balanceOf(deployer), beforeStakeRUSD + amount);
//     }


//     function testUnStakeRUSDViaAAVE() public {

//         uint256 amount = 1*1_000_000_000_000_000_000;
//         vm.startPrank(USDTWhale); 
//         IERC20(USDT).transfer(address(deployer), amount);
//         vm.stopPrank();
//         vm.startPrank(deployer);
//         IERC20(USDT).approve(address(market), amount);
//         market.mint(address(USDT),amount);

//         //check
//         assertEq(rusd.balanceOf(deployer), amount);

//         uint256 beforeStakeRUSD = srusd.balanceOf(deployer);
//         IERC20(address(rusd)).approve(address(srusd), amount);
//         //1 代表 aave
//         srusd.deposit(amount, address(USDT), deployer, 1);
//         //check
//         assertEq(srusd.balanceOf(deployer), beforeStakeRUSD + amount);


//         uint256 beforeUSDTBalance = IERC20(USDT).balanceOf(deployer);
//         //unstake
//         uint256 beforeUnStakeRUSD = srusd.balanceOf(deployer);
//         srusd.redeem(amount, address(USDT), deployer,deployer, 1);

//         uint256 afterUSDTBalance = IERC20(USDT).balanceOf(deployer);

//         //check
//         assertEq(srusd.balanceOf(deployer), beforeUnStakeRUSD - amount);
//         console.log(beforeUSDTBalance);
//         console.log(afterUSDTBalance);
//         console.log(afterUSDTBalance-beforeUSDTBalance);
//         //check
//         //assertEq(afterUSDTBalance, beforeUSDTBalance + amount);
//     }



//     function testStakeRUSDViaVenus() public {
//         uint256 amount = 1000*1_000_000_000_000_000_000;
//         vm.startPrank(USDTWhale); 
//         IERC20(USDT).transfer(address(deployer), amount);
//         vm.stopPrank();
//         vm.startPrank(deployer);
//         IERC20(USDT).approve(address(market), amount);
//         market.mint(address(USDT),amount);

//         //check
//         assertEq(rusd.balanceOf(deployer), amount);

//         uint256 beforeStakeRUSD = srusd.balanceOf(deployer);
//         IERC20(address(rusd)).approve(address(srusd), amount);
//         //2 代表 venus
//         srusd.deposit(amount, address(USDT), deployer, 2);
//         //check
//         assertEq(srusd.balanceOf(deployer), beforeStakeRUSD + amount);
//     }


//     function testUnStakeRUSDViaVenus() public {
//         uint256 amount = 1000*1_000_000_000_000_000_000;
//         vm.startPrank(USDTWhale); 
//         IERC20(USDT).transfer(address(deployer), amount);
//         vm.stopPrank();
//         vm.startPrank(deployer);
//         IERC20(USDT).approve(address(market), amount);
//         market.mint(address(USDT),amount);
//         //check 
//         assertEq(rusd.balanceOf(deployer), amount);

//         uint256 beforeStakeRUSD = srusd.balanceOf(deployer);
//         IERC20(address(rusd)).approve(address(srusd), amount);
//         //2 代表 venus
//         srusd.deposit(amount, address(USDT), deployer, 2);
//         //check
//         assertEq(srusd.balanceOf(deployer), beforeStakeRUSD + amount);
//         //unstake
//         uint256 beforeUSDTBalance = IERC20(USDT).balanceOf(deployer);

//         uint256 beforeUnStakeRUSD = srusd.balanceOf(deployer);
//         srusd.redeem(amount, address(USDT), deployer,deployer, 2);

//          uint256 afterUSDTBalance = IERC20(USDT).balanceOf(deployer);
//         //check
//         assertEq(srusd.balanceOf(deployer), beforeUnStakeRUSD - amount);

//          console.log(afterUSDTBalance-beforeUSDTBalance);
//     }



// }