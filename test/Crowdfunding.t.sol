// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ICrowdfunding} from "../src/interfaces/ICrowdfunding.sol";
import {Base} from "./Base.t.sol";

/// Rejects every ETH transfer, like a contract wallet without a receive function
contract Rejector {
    function create(ICrowdfunding target) external returns (uint256) {
        return target.createCampaign("Rejector", 1 ether, 1 days);
    }

    function withdraw(ICrowdfunding target, uint256 id) external {
        target.withdraw(id);
    }
}

contract CrowdfundingTest is Base {
    function test_CreateStoresCampaignAndEmits() public {
        vm.expectEmit(address(crowdfunding));
        emit ICrowdfunding.CampaignCreated(0, creator, "Campaign", GOAL, block.timestamp + DURATION);

        uint256 id = _create();

        ICrowdfunding.Campaign memory campaign = crowdfunding.getCampaign(id);
        assertEq(id, 0);
        assertEq(campaign.creator, creator);
        assertEq(campaign.goal, GOAL);
        assertEq(campaign.raised, 0);
        assertEq(campaign.deadline, block.timestamp + DURATION);
        assertEq(campaign.title, "Campaign");
        assertEq(uint256(crowdfunding.state(id)), uint256(ICrowdfunding.State.Active));
        assertEq(crowdfunding.campaignCount(), 1);
    }

    function test_RevertWhen_CreateByNonCreator() public {
        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.NotCreator.selector, stranger));
        vm.prank(stranger);
        crowdfunding.createCampaign("Mine", GOAL, DURATION);
    }

    function test_RevertWhen_CreateByRevokedCreator() public {
        vm.prank(admin);
        registry.revokeCreator(creator);

        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.NotCreator.selector, creator));
        _create();
    }

    function test_RevertWhen_CreateWithEmptyTitle() public {
        vm.expectRevert(ICrowdfunding.EmptyTitle.selector);
        vm.prank(creator);
        crowdfunding.createCampaign("", GOAL, DURATION);
    }

    function test_RevertWhen_CreateWithZeroGoal() public {
        vm.expectRevert(ICrowdfunding.ZeroGoal.selector);
        vm.prank(creator);
        crowdfunding.createCampaign("Campaign", 0, DURATION);
    }

    function test_CreateDurationBounds() public {
        uint256 min = crowdfunding.MIN_DURATION();
        uint256 max = crowdfunding.MAX_DURATION();

        vm.startPrank(creator);
        crowdfunding.createCampaign("Shortest", GOAL, min);
        crowdfunding.createCampaign("Longest", GOAL, max);

        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.InvalidDuration.selector, min - 1));
        crowdfunding.createCampaign("Too short", GOAL, min - 1);

        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.InvalidDuration.selector, max + 1));
        crowdfunding.createCampaign("Too long", GOAL, max + 1);
        vm.stopPrank();
    }

    function test_ContributeRecordsAndEmits() public {
        uint256 id = _create();

        vm.expectEmit(address(crowdfunding));
        emit ICrowdfunding.Contributed(id, alice, 1 ether, 1 ether);
        _contribute(alice, id, 1 ether);

        vm.expectEmit(address(crowdfunding));
        emit ICrowdfunding.Contributed(id, alice, 0.5 ether, 1.5 ether);
        _contribute(alice, id, 0.5 ether);

        assertEq(crowdfunding.contributionOf(id, alice), 1.5 ether);
        assertEq(crowdfunding.getCampaign(id).raised, 1.5 ether);
        assertEq(address(crowdfunding).balance, 1.5 ether);
    }

    function test_ContributeAfterGoalReachedWhileActive() public {
        uint256 id = _create();
        _contribute(alice, id, GOAL);
        _contribute(bob, id, 1 ether);

        assertEq(crowdfunding.getCampaign(id).raised, GOAL + 1 ether);
        assertEq(uint256(crowdfunding.state(id)), uint256(ICrowdfunding.State.Active));
    }

    function test_RevertWhen_ContributeZero() public {
        uint256 id = _create();

        vm.expectRevert(ICrowdfunding.ZeroAmount.selector);
        _contribute(alice, id, 0);
    }

    function test_RevertWhen_ContributeToMissingCampaign() public {
        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.CampaignNotFound.selector, 7));
        _contribute(alice, 7, 1 ether);
    }

    function test_ContributeLastSecondBeforeDeadline() public {
        uint256 id = _create();
        vm.warp(_deadline(id) - 1);

        _contribute(alice, id, 1 ether);

        assertEq(crowdfunding.contributionOf(id, alice), 1 ether);
    }

    function test_RevertWhen_ContributeAtDeadline() public {
        uint256 id = _create();
        vm.warp(_deadline(id));

        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.WrongState.selector, id, ICrowdfunding.State.Failed));
        _contribute(alice, id, 1 ether);
    }

    function test_StateTransitions() public {
        uint256 reached = _create();
        uint256 missed = _create();
        _contribute(alice, reached, GOAL);
        _contribute(alice, missed, GOAL - 1);

        assertEq(uint256(crowdfunding.state(reached)), uint256(ICrowdfunding.State.Active));
        vm.warp(_deadline(reached));
        assertEq(uint256(crowdfunding.state(reached)), uint256(ICrowdfunding.State.Successful));
        assertEq(uint256(crowdfunding.state(missed)), uint256(ICrowdfunding.State.Failed));

        vm.prank(creator);
        crowdfunding.withdraw(reached);
        assertEq(uint256(crowdfunding.state(reached)), uint256(ICrowdfunding.State.PaidOut));
    }

    function test_RevertWhen_StateOfMissingCampaign() public {
        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.CampaignNotFound.selector, 0));
        crowdfunding.state(0);

        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.CampaignNotFound.selector, 0));
        crowdfunding.getCampaign(0);
    }

    function test_WithdrawPaysCreator() public {
        uint256 id = _successful();

        vm.expectEmit(address(crowdfunding));
        emit ICrowdfunding.Withdrawn(id, creator, GOAL);

        vm.prank(creator);
        crowdfunding.withdraw(id);

        assertEq(creator.balance, GOAL);
        assertEq(address(crowdfunding).balance, 0);
        assertTrue(crowdfunding.getCampaign(id).paidOut);
    }

    function test_RevertWhen_WithdrawBeforeDeadline() public {
        uint256 id = _create();
        _contribute(alice, id, GOAL);

        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.WrongState.selector, id, ICrowdfunding.State.Active));
        vm.prank(creator);
        crowdfunding.withdraw(id);
    }

    function test_RevertWhen_WithdrawFailedCampaign() public {
        uint256 id = _failed();

        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.WrongState.selector, id, ICrowdfunding.State.Failed));
        vm.prank(creator);
        crowdfunding.withdraw(id);
    }

    function test_RevertWhen_WithdrawByOther() public {
        uint256 id = _successful();

        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.NotCampaignCreator.selector, id, alice));
        vm.prank(alice);
        crowdfunding.withdraw(id);
    }

    function test_RevertWhen_WithdrawTwice() public {
        uint256 id = _successful();

        vm.startPrank(creator);
        crowdfunding.withdraw(id);

        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.WrongState.selector, id, ICrowdfunding.State.PaidOut));
        crowdfunding.withdraw(id);
        vm.stopPrank();
    }

    function test_RevertWhen_WithdrawToRejectingCreator() public {
        Rejector rejector = new Rejector();
        vm.prank(admin);
        registry.approveCreator(address(rejector), "Rejector");

        uint256 id = rejector.create(crowdfunding);
        _contribute(alice, id, 1 ether);
        vm.warp(_deadline(id));

        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.TransferFailed.selector, address(rejector), 1 ether));
        rejector.withdraw(crowdfunding, id);
    }

    function test_RefundReturnsContribution() public {
        uint256 id = _failed();
        uint256 before = alice.balance;

        vm.expectEmit(address(crowdfunding));
        emit ICrowdfunding.Refunded(id, alice, 1 ether);

        vm.prank(alice);
        crowdfunding.refund(id);

        assertEq(alice.balance, before + 1 ether);
        assertEq(crowdfunding.contributionOf(id, alice), 0);
        assertEq(address(crowdfunding).balance, 0.5 ether);
    }

    function test_RevertWhen_RefundBeforeDeadline() public {
        uint256 id = _create();
        _contribute(alice, id, 1 ether);

        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.WrongState.selector, id, ICrowdfunding.State.Active));
        vm.prank(alice);
        crowdfunding.refund(id);
    }

    function test_RevertWhen_RefundSuccessfulCampaign() public {
        uint256 id = _successful();

        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.WrongState.selector, id, ICrowdfunding.State.Successful));
        vm.prank(alice);
        crowdfunding.refund(id);
    }

    function test_RevertWhen_RefundTwice() public {
        uint256 id = _failed();

        vm.startPrank(alice);
        crowdfunding.refund(id);

        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.NothingToRefund.selector, id, alice));
        crowdfunding.refund(id);
        vm.stopPrank();
    }

    function test_ClaimRewardMintsTokens() public {
        uint256 id = _successful();

        vm.expectEmit(address(crowdfunding));
        emit ICrowdfunding.RewardClaimed(id, alice, 1.5 ether * RATE);

        vm.prank(alice);
        crowdfunding.claimReward(id);

        assertEq(token.balanceOf(alice), 1.5 ether * RATE);
        assertEq(crowdfunding.contributionOf(id, alice), 0);
    }

    function test_ClaimRewardAfterPayout() public {
        uint256 id = _successful();
        vm.prank(creator);
        crowdfunding.withdraw(id);

        vm.prank(bob);
        crowdfunding.claimReward(id);

        assertEq(token.balanceOf(bob), 0.5 ether * RATE);
    }

    function test_RevertWhen_ClaimRewardFailedCampaign() public {
        uint256 id = _failed();

        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.WrongState.selector, id, ICrowdfunding.State.Failed));
        vm.prank(alice);
        crowdfunding.claimReward(id);
    }

    function test_RevertWhen_ClaimRewardTwice() public {
        uint256 id = _successful();

        vm.startPrank(alice);
        crowdfunding.claimReward(id);

        vm.expectRevert(abi.encodeWithSelector(ICrowdfunding.NothingToClaim.selector, id, alice));
        crowdfunding.claimReward(id);
        vm.stopPrank();
    }

    function test_PauseStopsCriticalFunctions() public {
        uint256 id = _create();
        vm.prank(admin);
        crowdfunding.pause();

        vm.expectRevert(Pausable.EnforcedPause.selector);
        _create();

        vm.expectRevert(Pausable.EnforcedPause.selector);
        _contribute(alice, id, 1 ether);

        vm.expectRevert(Pausable.EnforcedPause.selector);
        vm.prank(creator);
        crowdfunding.withdraw(id);
    }

    function test_RefundAndClaimWorkWhilePaused() public {
        uint256 failed = _create();
        uint256 reached = _create();
        _contribute(alice, failed, 1 ether);
        _contribute(alice, reached, GOAL);
        vm.warp(_deadline(reached));

        vm.prank(admin);
        crowdfunding.pause();

        vm.startPrank(alice);
        crowdfunding.refund(failed);
        crowdfunding.claimReward(reached);
        vm.stopPrank();

        assertEq(crowdfunding.contributionOf(failed, alice), 0);
        assertEq(token.balanceOf(alice), GOAL * RATE);
    }

    function test_UnpauseResumes() public {
        vm.startPrank(admin);
        crowdfunding.pause();
        crowdfunding.unpause();
        vm.stopPrank();

        assertFalse(crowdfunding.paused());
        _create();
    }

    function test_RevertWhen_PauseByStranger() public {
        vm.expectRevert(
            abi.encodeWithSelector(
                IAccessControl.AccessControlUnauthorizedAccount.selector, stranger, crowdfunding.PAUSER_ROLE()
            )
        );
        vm.prank(stranger);
        crowdfunding.pause();
    }

    function test_GetCampaignsPages() public {
        for (uint256 i = 0; i < 5; i++) {
            _create();
        }

        ICrowdfunding.Campaign[] memory first = crowdfunding.getCampaigns(0, 2);
        assertEq(first.length, 2);
        assertEq(first[0].creator, creator);

        assertEq(crowdfunding.getCampaigns(4, 2).length, 1);
        assertEq(crowdfunding.getCampaigns(5, 2).length, 0);
    }

    function testFuzz_RefundReturnsExactAmount(uint96 amount) public {
        amount = uint96(bound(amount, 1, GOAL - 1));
        uint256 id = _create();
        _contribute(alice, id, amount);
        vm.warp(_deadline(id));
        uint256 before = alice.balance;

        vm.prank(alice);
        crowdfunding.refund(id);

        assertEq(alice.balance, before + amount);
        assertEq(address(crowdfunding).balance, 0);
    }

    function testFuzz_RewardIsProportional(uint96 a, uint96 b) public {
        a = uint96(bound(a, 1, 50 ether));
        b = uint96(bound(b, a >= GOAL ? 1 : GOAL - a, 50 ether));
        uint256 id = _create();
        _contribute(alice, id, a);
        _contribute(bob, id, b);
        vm.warp(_deadline(id));

        vm.prank(alice);
        crowdfunding.claimReward(id);
        vm.prank(bob);
        crowdfunding.claimReward(id);

        assertEq(token.balanceOf(alice), uint256(a) * RATE);
        assertEq(token.totalSupply(), (uint256(a) + b) * RATE);
    }
}
