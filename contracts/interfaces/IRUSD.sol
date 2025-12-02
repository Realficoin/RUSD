pragma solidity ^0.8.0;


interface IRUSD {
    function mint(uint256 amount, address recipient) external;
    function burn(uint256 amount, address recipient) external;
    function balanceOf(address account) external view returns (uint256);
    function totalSupply() external view returns (uint256);
}
