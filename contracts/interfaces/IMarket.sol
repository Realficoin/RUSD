pragma solidity ^0.8.0;


interface IMarket {

    function totalAssets() external view returns (uint256);
    function mint(address asset, uint256 amount) external;
    function redeem(address asset, uint256 amount) external;
    function redeem(address asset, uint256 amount, address receiver) external;
    function claimRedeem(address owner) external;
    function withdrawRUSD(uint256 amount) external;
    function setMinRedeemDelay(uint256 delay) external;
    function minRedeemDelay() external view returns (uint256);
    function pendingRedeems(address owner) external view returns (
        address asset,
        uint256 amount,
        uint256 rusdAmount,
        address receiver,
        uint256 readyAt
    );
    function blacklist(address account) external view returns (bool);

}