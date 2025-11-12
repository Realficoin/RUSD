pragma solidity ^0.8.0;


interface IMarket {

    function totalAssets() external view returns (uint256);
    function mint(address asset, uint256 amount) external;
    function redeem(address asset, uint256 amount) external;
    function withdrawRUSD(uint256 amount) external;

}