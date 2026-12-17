// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Crowdfunding} from "../src/Crowdfunding.sol";
import {ICrowdfunding} from "../src/interfaces/ICrowdfunding.sol";
import {RewardToken} from "../src/RewardToken.sol";
import {Base} from "./Base.t.sol";

/// Random sequences of valid user actions; ghost totals record the ETH that moved
contract Handler is Test {
    Crowdfunding internal crowdfunding;
    address internal creator;
    address[] internal users;

    uint256 public deposited;
    uint256 public refunded;
    uint256 public withdrawn;
    uint256 public claimed;

    constructor(Crowdfunding crowdfunding_, address creator_) {
        crowdfunding = crowdfunding_;
        creator = creator_;
        users.push(makeAddr("user0"));
        users.push(makeAddr("user1"));
        users.push(makeAddr("user2"));
    }

    function usersCount() external view returns (uint256) {
        return users.length;
    }

    function userAt(uint256 i) external view returns (address) {
        return users[i];
    }

    function create(uint256 goal, uint256 duration) external {
        goal = bound(goal, 0.01 ether, 20 ether);
        duration = bound(duration, 1 minutes, 30 days);

        vm.prank(creator);
        crowdfunding.createCampaign("Fuzz", uint128(goal), duration);
    }

    function contribute(uint256 seed, uint256 userSeed, uint256 amount) external {
        (bool found, uint256 id) = _pick(seed, ICrowdfunding.State.Active);
        if (!found) return;
        address user = users[userSeed % users.length];
        amount = bound(amount, 1, 10 ether);

        vm.deal(user, amount);
        vm.prank(user);
        crowdfunding.contribute{value: amount}(id);
        deposited += amount;
    }

    function warp(uint256 seconds_) external {
        vm.warp(block.timestamp + bound(seconds_, 1, 10 days));
    }

    function refund(uint256 seed, uint256 userSeed) external {
        (bool found, uint256 id) = _pick(seed, ICrowdfunding.State.Failed);
        if (!found) return;
        address user = users[userSeed % users.length];
        uint256 amount = crowdfunding.contributionOf(id, user);
        if (amount == 0) return;

        vm.prank(user);
        crowdfunding.refund(id);
        refunded += amount;
    }

    function withdraw(uint256 seed) external {
        (bool found, uint256 id) = _pick(seed, ICrowdfunding.State.Successful);
        if (!found) return;

        vm.prank(creator);
        crowdfunding.withdraw(id);
        withdrawn += crowdfunding.getCampaign(id).raised;
    }

    function claim(uint256 seed, uint256 userSeed) external {
        (bool found, uint256 id) = _pick(seed, ICrowdfunding.State.Successful);
        if (!found) return;
        address user = users[userSeed % users.length];
        uint256 amount = crowdfunding.contributionOf(id, user);
        if (amount == 0) return;

        vm.prank(user);
        crowdfunding.claimReward(id);
        claimed += amount;
    }

    /// First campaign in `state`, searching from a random start
    function _pick(uint256 seed, ICrowdfunding.State wanted) internal view returns (bool, uint256) {
        uint256 count = crowdfunding.campaignCount();
        for (uint256 i = 0; i < count; i++) {
            uint256 id = (seed % count + i) % count;
            if (crowdfunding.state(id) == wanted) return (true, id);
        }
        return (false, 0);
    }
}

contract InvariantTest is Base {
    Handler internal handler;

    function setUp() public override {
        super.setUp();
        handler = new Handler(crowdfunding, creator);
        targetContract(address(handler));
    }

    /// The contract holds exactly the ETH paid in and not yet paid out
    function invariant_BalanceMatchesFlows() public view {
        assertEq(address(crowdfunding).balance, handler.deposited() - handler.refunded() - handler.withdrawn());
    }

    /// Reward tokens exist only for contributions to successful campaigns
    function invariant_RewardsMatchClaims() public view {
        assertEq(token.totalSupply(), handler.claimed() * RATE);
    }

    /// Each campaign's open contributions never exceed what it raised
    function invariant_ContributionsWithinRaised() public view {
        uint256 count = crowdfunding.campaignCount();
        for (uint256 id = 0; id < count; id++) {
            uint256 open;
            for (uint256 u = 0; u < handler.usersCount(); u++) {
                open += crowdfunding.contributionOf(id, handler.userAt(u));
            }
            assertLe(open, crowdfunding.getCampaign(id).raised);
        }
    }
}
