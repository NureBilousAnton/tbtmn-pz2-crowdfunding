// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {ICreatorRegistry} from "./interfaces/ICreatorRegistry.sol";

/// @title Registry of approved campaign creators
/// @notice Moderators approve and revoke creators; the admin manages moderators
contract CreatorRegistry is AccessControl, ICreatorRegistry {
    bytes32 public constant MODERATOR_ROLE = keccak256("MODERATOR_ROLE");

    mapping(address => Creator) private _creators;
    address[] private _accounts;

    /// @param admin Receives the admin and moderator roles
    constructor(address admin) {
        if (admin == address(0)) revert ZeroAddress();

        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(MODERATOR_ROLE, admin);
    }

    /// @inheritdoc ICreatorRegistry
    function approveCreator(address creator, string calldata name) external onlyRole(MODERATOR_ROLE) {
        if (creator == address(0)) revert ZeroAddress();
        if (bytes(name).length == 0) revert EmptyName();

        Creator storage record = _creators[creator];
        if (record.approvedAt == 0) _accounts.push(creator);

        record.name = name;
        record.approvedAt = uint64(block.timestamp);
        record.active = true;

        emit CreatorApproved(creator, name, msg.sender);
    }

    /// @inheritdoc ICreatorRegistry
    function revokeCreator(address creator) external onlyRole(MODERATOR_ROLE) {
        Creator storage record = _creators[creator];
        if (!record.active) revert NotApproved(creator);

        record.active = false;

        emit CreatorRevoked(creator, msg.sender);
    }

    /// @inheritdoc ICreatorRegistry
    function isCreator(address account) external view returns (bool) {
        return _creators[account].active;
    }

    /// @inheritdoc ICreatorRegistry
    function creatorOf(address account) external view returns (Creator memory) {
        return _creators[account];
    }

    /// @inheritdoc ICreatorRegistry
    function creatorCount() external view returns (uint256) {
        return _accounts.length;
    }

    /// @inheritdoc ICreatorRegistry
    function getCreators(uint256 offset, uint256 limit)
        external
        view
        returns (address[] memory accounts, Creator[] memory records)
    {
        uint256 total = _accounts.length;
        uint256 end = offset + limit;
        if (end > total) end = total;
        uint256 size = offset < end ? end - offset : 0;

        accounts = new address[](size);
        records = new Creator[](size);
        for (uint256 i = 0; i < size; i++) {
            accounts[i] = _accounts[offset + i];
            records[i] = _creators[accounts[i]];
        }
    }
}
