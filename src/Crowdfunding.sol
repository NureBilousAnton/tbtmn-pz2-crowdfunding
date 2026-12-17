// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {SafeCast} from "@openzeppelin/contracts/utils/math/SafeCast.sol";
import {ICreatorRegistry} from "./interfaces/ICreatorRegistry.sol";
import {ICrowdfunding} from "./interfaces/ICrowdfunding.sol";
import {IRewardToken} from "./interfaces/IRewardToken.sol";

/// @title Crowdfunding campaigns with a goal, a deadline and refunds
/// @notice Contributors pay in ETH. If the goal is reached by the deadline, the creator withdraws
/// the funds and contributors claim reward tokens; otherwise contributors take their ETH back.
contract Crowdfunding is AccessControl, Pausable, ICrowdfunding {
    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");
    uint256 public constant MIN_DURATION = 1 minutes;
    uint256 public constant MAX_DURATION = 90 days;

    ICreatorRegistry public immutable registry;
    IRewardToken public immutable rewardToken;

    /// @notice Reward token units minted per wei contributed
    uint256 public immutable rewardRate;

    /// @inheritdoc ICrowdfunding
    uint256 public campaignCount;

    mapping(uint256 => Campaign) internal _campaigns;
    mapping(uint256 => mapping(address => uint256)) internal _contributions;

    /// @param admin Receives the admin and pauser roles
    constructor(ICreatorRegistry registry_, IRewardToken rewardToken_, uint256 rewardRate_, address admin) {
        registry = registry_;
        rewardToken = rewardToken_;
        rewardRate = rewardRate_;

        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(PAUSER_ROLE, admin);
    }

    /// @notice Stops campaign creation, contributions and withdrawals
    /// @dev Only PAUSER_ROLE; refunds and reward claims stay available
    function pause() external onlyRole(PAUSER_ROLE) {
        _pause();
    }

    /// @notice Resumes the functions stopped by `pause`
    /// @dev Only PAUSER_ROLE
    function unpause() external onlyRole(PAUSER_ROLE) {
        _unpause();
    }

    /// @inheritdoc ICrowdfunding
    function createCampaign(string calldata title, uint128 goal, uint256 duration)
        external
        whenNotPaused
        returns (uint256 id)
    {
        if (!registry.isCreator(msg.sender)) revert NotCreator(msg.sender);
        if (bytes(title).length == 0) revert EmptyTitle();
        if (goal == 0) revert ZeroGoal();
        if (duration < MIN_DURATION || duration > MAX_DURATION) revert InvalidDuration(duration);

        id = campaignCount++;
        // The duration is capped, and uint40 seconds last until the year 36812
        uint40 deadline = uint40(block.timestamp + duration);
        _campaigns[id] =
            Campaign({creator: msg.sender, deadline: deadline, paidOut: false, goal: goal, raised: 0, title: title});

        emit CampaignCreated(id, msg.sender, title, goal, deadline);
    }

    /// @inheritdoc ICrowdfunding
    function contribute(uint256 id) external payable whenNotPaused {
        if (msg.value == 0) revert ZeroAmount();
        _requireState(id, State.Active);

        Campaign storage campaign = _campaigns[id];
        uint128 raised = SafeCast.toUint128(campaign.raised + msg.value);
        campaign.raised = raised;
        _contributions[id][msg.sender] += msg.value;

        emit Contributed(id, msg.sender, msg.value, raised);
    }

    /// @inheritdoc ICrowdfunding
    function withdraw(uint256 id) external whenNotPaused {
        _requireState(id, State.Successful);
        Campaign storage campaign = _campaigns[id];
        if (msg.sender != campaign.creator) revert NotCampaignCreator(id, msg.sender);

        campaign.paidOut = true;
        uint256 amount = campaign.raised;

        emit Withdrawn(id, msg.sender, amount);
        _send(msg.sender, amount);
    }

    /// @inheritdoc ICrowdfunding
    function refund(uint256 id) external virtual {
        _requireState(id, State.Failed);
        uint256 amount = _contributions[id][msg.sender];
        if (amount == 0) revert NothingToRefund(id, msg.sender);

        _contributions[id][msg.sender] = 0;

        emit Refunded(id, msg.sender, amount);
        _send(msg.sender, amount);
    }

    /// @inheritdoc ICrowdfunding
    function claimReward(uint256 id) external {
        State current = state(id);
        if (current != State.Successful && current != State.PaidOut) revert WrongState(id, current);
        uint256 amount = _contributions[id][msg.sender];
        if (amount == 0) revert NothingToClaim(id, msg.sender);

        _contributions[id][msg.sender] = 0;
        uint256 reward = amount * rewardRate;

        emit RewardClaimed(id, msg.sender, reward);
        rewardToken.mint(msg.sender, reward);
    }

    /// @inheritdoc ICrowdfunding
    function state(uint256 id) public view returns (State) {
        if (id >= campaignCount) revert CampaignNotFound(id);
        Campaign storage campaign = _campaigns[id];

        if (campaign.paidOut) return State.PaidOut;
        // A validator can shift the timestamp by seconds, which is negligible against minute-long campaigns
        // slither-disable-next-line timestamp
        if (block.timestamp < campaign.deadline) return State.Active;
        return campaign.raised >= campaign.goal ? State.Successful : State.Failed;
    }

    /// @inheritdoc ICrowdfunding
    function getCampaign(uint256 id) external view returns (Campaign memory) {
        if (id >= campaignCount) revert CampaignNotFound(id);
        return _campaigns[id];
    }

    /// @inheritdoc ICrowdfunding
    function getCampaigns(uint256 offset, uint256 limit) external view returns (Campaign[] memory page) {
        uint256 end = offset + limit;
        if (end > campaignCount) end = campaignCount;
        uint256 size = offset < end ? end - offset : 0;

        page = new Campaign[](size);
        for (uint256 i = 0; i < size; i++) {
            page[i] = _campaigns[offset + i];
        }
    }

    /// @inheritdoc ICrowdfunding
    function contributionOf(uint256 id, address account) external view returns (uint256) {
        return _contributions[id][account];
    }

    function _requireState(uint256 id, State expected) internal view {
        State current = state(id);
        if (current != expected) revert WrongState(id, current);
    }

    function _send(address to, uint256 amount) internal {
        // The recipient is the caller entitled to `amount`, and its claim is cleared before this call
        // slither-disable-next-line arbitrary-send-eth,low-level-calls
        (bool ok,) = to.call{value: amount}("");
        if (!ok) revert TransferFailed(to, amount);
    }
}
