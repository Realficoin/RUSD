// import { expect } from "chai";
// import { network } from "hardhat";

// const { ethers } = await network.connect();

// describe("Counter", function () {
//   it("Should emit the Increment event when calling the inc() function", async function () {
//     const counter = await ethers.deployContract("Counter");

//     await expect(counter.inc()).to.emit(counter, "Increment").withArgs(1n);
//   });

//   it("The sum of the Increment events should match the current value", async function () {
//     const counter = await ethers.deployContract("Counter");
//     const deploymentBlockNumber = await ethers.provider.getBlockNumber();

//     // run a series of increments
//     for (let i = 1; i <= 10; i++) {
//       await counter.incBy(i);
//     }

//     const events = await counter.queryFilter(
//       counter.filters.Increment(),
//       deploymentBlockNumber,
//       "latest",
//     );

//     // check that the aggregated events match the current value
//     let total = 0n;
//     for (const event of events) {
//       total += event.args.by;
//     }

//     expect(await counter.x()).to.equal(total);
//   });
// });

//Mock 借贷合约

//部署合约
//1.先部署 RUSD 合约
//2.Treasury 合约
//3.Config 合约
//4.Market 合约
//6.Mock LendingPool 合约
//7.Adapter 合约
//8.Vault 合约
//9.sRUSDVault 合约


//权限设置
