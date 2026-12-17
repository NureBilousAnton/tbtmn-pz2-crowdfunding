// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Crowdfunding} from "../src/Crowdfunding.sol";
import {Attacker} from "./attack/Attacker.sol";
import {VulnerableCrowdfunding} from "./attack/VulnerableCrowdfunding.sol";
import {Base} from "./Base.t.sol";

/// One attack scenario, run against the vulnerable copy and the real contract
abstract contract ReentrancyScenario is Base {
    address internal thief = makeAddr("thief");
    Attacker internal attacker;
    uint256 internal reached;
    uint256 internal missed;

    function setUp() public override {
        super.setUp();

        vm.prank(thief);
        attacker = new Attacker(crowdfunding);
        vm.deal(thief, 1 ether);

        // Honest money sits in the contract: 4.5 ETH of a successful campaign and 0.5 ETH of a failed one
        reached = _create();
        missed = _create();
        _contribute(alice, reached, 4.5 ether);
        _contribute(bob, missed, 0.5 ether);

        vm.prank(thief);
        attacker.contribute{value: 1 ether}(missed);

        vm.warp(_deadline(missed));
        assertEq(address(crowdfunding).balance, 6 ether);
    }

    function _attack() internal {
        vm.prank(thief);
        attacker.attack();
    }
}

contract ReentrancyVulnerableTest is ReentrancyScenario {
    function _deployCrowdfunding() internal override returns (Crowdfunding) {
        return new VulnerableCrowdfunding(registry, token, RATE, admin);
    }

    function test_AttackDrainsVulnerableCopy() public {
        _attack();

        assertEq(thief.balance, 6 ether);
        assertEq(address(crowdfunding).balance, 0);
        assertEq(attacker.reentries(), 5);

        vm.expectRevert();
        vm.prank(creator);
        crowdfunding.withdraw(reached);
    }
}

contract ReentrancyFixedTest is ReentrancyScenario {
    function test_AttackFailsOnFixedContract() public {
        _attack();

        assertEq(thief.balance, 1 ether);
        assertEq(address(crowdfunding).balance, 5 ether);
        assertEq(attacker.reentries(), 0);

        vm.prank(creator);
        crowdfunding.withdraw(reached);
        assertEq(creator.balance, 4.5 ether);

        vm.prank(bob);
        crowdfunding.refund(missed);
        assertEq(bob.balance, 100 ether);
    }
}
