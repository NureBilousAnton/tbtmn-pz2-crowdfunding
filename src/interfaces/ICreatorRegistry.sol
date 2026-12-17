// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title Registry of approved campaign creators
interface ICreatorRegistry {
    struct Creator {
        string name;
        uint64 approvedAt;
        bool active;
    }

    /// @notice Emitted when a moderator approves a creator or renames an approved one
    event CreatorApproved(address indexed creator, string name, address indexed moderator);

    /// @notice Emitted when a moderator revokes a creator
    event CreatorRevoked(address indexed creator, address indexed moderator);

    error ZeroAddress();
    error EmptyName();
    error NotApproved(address creator);

    /// @notice Approves `creator` under the display name `name`
    /// @dev Only MODERATOR_ROLE; approving an active creator again updates the name
    function approveCreator(address creator, string calldata name) external;

    /// @notice Revokes `creator`, so it can no longer start campaigns
    /// @dev Only MODERATOR_ROLE; campaigns already started are not affected
    function revokeCreator(address creator) external;

    /// @notice Whether `account` may start campaigns
    function isCreator(address account) external view returns (bool);

    /// @notice The registry record of `account`, empty if it was never approved
    function creatorOf(address account) external view returns (Creator memory);

    /// @notice Number of accounts ever approved
    function creatorCount() external view returns (uint256);

    /// @notice Up to `limit` approved accounts starting at index `offset`, in approval order
    function getCreators(uint256 offset, uint256 limit)
        external
        view
        returns (address[] memory accounts, Creator[] memory records);
}
