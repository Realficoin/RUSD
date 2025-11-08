// // SPDX-License-Identifier: MIT
// pragma solidity ^0.8.20;

// import "forge-std/Test.sol";

// import {sRUSDVault} from "../../../contracts/sRUSDVault.sol";

// import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";





// contract DebugTest is Test {
//     sRUSDVault rusd;

//     function setUpTest() public {
//         uint256 forkId=vm.createSelectFork(
//             string.concat("https://bsc-mainnet.infura.io/v3/", vm.envString("INFURA_API_KEY")),66162652
//         );
//         rusd= sRUSDVault(0xCa4e76cc492B0164d90a1c88F461b38Bb78611f7);
//     }


//     function testDebugUnstake() public {
//         setUpTest();
//         address owner=0x2c9672cCD0052b984d3f10d355D3760694202D05;
//         // address rusd=0xCa4e76cc492B0164d90a1c88F461b38Bb78611f7;
//         vm.startPrank(owner);
//         IERC20(rusd).approve(address(rusd), 1*1_000_000_000_000_000_000);
//         sRUSDVault.redeem(1*1_000_000_000_000_000_000, address(0x55d398326f99059fF775485246999027B3197955), owner, owner, 1);

//         //console.log("hello world");
//     }
// }