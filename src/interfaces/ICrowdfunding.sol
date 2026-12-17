// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title Crowdfunding campaigns with a goal, a deadline and refunds
interface ICrowdfunding {
    enum State {
        Active,
        Successful,
        Failed,
        PaidOut
    }

    struct Campaign {
        address creator;
        uint256 goal;
        uint256 raised;
        uint256 deadline;
        bool paidOut;
        string title;
    }

    /// @notice Emitted when a creator starts a campaign
    event CampaignCreated(
        uint256 indexed id, address indexed creator, string title, uint256 goal, uint256 deadline
    );

    /// @notice Emitted on every contribution; `raised` is the campaign total after it
    event Contributed(uint256 indexed id, address indexed contributor, uint256 amount, uint256 raised);

    /// @notice Emitted when a contributor takes back a contribution to a failed campaign
    event Refunded(uint256 indexed id, address indexed contributor, uint256 amount);

    /// @notice Emitted when the creator takes the funds of a successful campaign
    event Withdrawn(uint256 indexed id, address indexed creator, uint256 amount);

    /// @notice Emitted when a contributor of a successful campaign claims reward tokens
    event RewardClaimed(uint256 indexed id, address indexed contributor, uint256 amount);

    error NotCreator(address account);
    error EmptyTitle();
    error ZeroGoal();
    error InvalidDuration(uint256 duration);
    error CampaignNotFound(uint256 id);
    error ZeroAmount();
    error WrongState(uint256 id, State state);
    error NotCampaignCreator(uint256 id, address account);
    error NothingToRefund(uint256 id, address account);
    error NothingToClaim(uint256 id, address account);
    error TransferFailed(address to, uint256 amount);

    /// @notice Starts a campaign that collects `goal` wei within `duration` seconds
    /// @dev Only approved creators of the registry; paused calls revert
    /// @return id The new campaign id
    function createCampaign(string calldata title, uint256 goal, uint256 duration) external returns (uint256 id);

    /// @notice Contributes the sent ETH to campaign `id` before its deadline
    /// @dev Paused calls revert
    function contribute(uint256 id) external payable;

    /// @notice Sends the funds of a successful campaign to its creator
    /// @dev Only the campaign creator, once; paused calls revert
    function withdraw(uint256 id) external;

    /// @notice Returns the caller's whole contribution to a failed campaign
    /// @dev Works while paused, so contributors can always leave
    function refund(uint256 id) external;

    /// @notice Mints reward tokens for the caller's contribution to a successful campaign
    function claimReward(uint256 id) external;

    /// @notice Current state of campaign `id`
    function state(uint256 id) external view returns (State);

    /// @notice Campaign `id`
    function getCampaign(uint256 id) external view returns (Campaign memory);

    /// @notice Up to `limit` campaigns starting at id `offset`
    function getCampaigns(uint256 offset, uint256 limit) external view returns (Campaign[] memory page);

    /// @notice Amount `account` contributed to campaign `id` and has not refunded or claimed yet
    function contributionOf(uint256 id, address account) external view returns (uint256);

    /// @notice Number of campaigns created
    function campaignCount() external view returns (uint256);
}
