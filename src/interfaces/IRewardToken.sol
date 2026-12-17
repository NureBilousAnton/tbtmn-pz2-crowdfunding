// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title Reward token minted to contributors of successful campaigns
interface IRewardToken {
    /// @notice Mints `amount` tokens to `to`
    /// @dev Only MINTER_ROLE
    function mint(address to, uint256 amount) external;
}
