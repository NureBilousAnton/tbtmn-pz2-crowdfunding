// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Base} from "./Base.t.sol";

/// One successful and one failed campaign plus the admin actions, used only for the gas report
contract GasTest is Base {
    function test_Scenario() public {
        uint256 reached = _create();
        uint256 missed = _create();

        _contribute(alice, reached, 1 ether);
        _contribute(alice, reached, 0.5 ether);
        _contribute(bob, reached, 0.5 ether);
        _contribute(bob, missed, 1 ether);
        vm.warp(_deadline(missed));

        vm.prank(creator);
        crowdfunding.withdraw(reached);
        vm.prank(alice);
        crowdfunding.claimReward(reached);
        vm.prank(bob);
        crowdfunding.refund(missed);

        vm.startPrank(admin);
        crowdfunding.pause();
        crowdfunding.unpause();
        registry.revokeCreator(creator);
        vm.stopPrank();
    }
}
