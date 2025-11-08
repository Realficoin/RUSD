
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "./BaseTest.t.sol";


contract MarketTest is BaseTest {
//     // This function is called before each unit test
    function setUp() public {
        setUpTest();
    }

    function testMintRUSD() public {
        uint256 amount = 1000*1_000_000_000_000_000_000;
        vm.startPrank(USDTWhale); 
        IERC20(USDT).transfer(address(deployer), amount);
        vm.stopPrank();
        vm.startPrank(deployer);
        IERC20(USDT).approve(address(market), amount);

        uint256 beforeRusdBalance = rusd.balanceOf(deployer);
        uint256 beforeUsdtBalance = IERC20(USDT).balanceOf(address(treasury));
        market.mint(address(USDT),amount,1);
        uint256 afterRusdBalance = rusd.balanceOf(deployer);
        uint256 afterUsdtBalance = IERC20(USDT).balanceOf(address(treasury));
        //check
        assertEq(afterRusdBalance, beforeRusdBalance + amount);
        assertEq(afterUsdtBalance, beforeUsdtBalance + amount);
    }


//     function testBurnRUSD() public {
//         uint256 amount = 10000*1_000_000_000_000_000_000;
//         vm.startPrank(USDTWhale); 
//         IERC20(USDT).transfer(address(treasury), amount);
//         vm.stopPrank();


//         vm.startPrank(deployer); 
//         rusd.mint(amount, deployer);
//         uint256 beforeRusdBalance = rusd.balanceOf(deployer);
//         uint256 beforeUsdtBalance = IERC20(USDT).balanceOf(address(treasury));
//         IERC20(rusd).approve(address(market), amount);
//         market.redeem(address(USDT), amount);

//         vm.stopPrank();
//         uint256 afterRusdBalance = rusd.balanceOf(deployer);
//         uint256 afterUsdtBalance = IERC20(USDT).balanceOf(address(treasury));

//         //check
//         assertEq(afterRusdBalance, beforeRusdBalance - amount);
//         assertEq(afterUsdtBalance, beforeUsdtBalance - amount);
//     }


}