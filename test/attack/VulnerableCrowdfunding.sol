// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Crowdfunding} from "../../src/Crowdfunding.sol";
import {ICreatorRegistry} from "../../src/interfaces/ICreatorRegistry.sol";
import {IRewardToken} from "../../src/interfaces/IRewardToken.sol";

/// Crowdfunding with a deliberately broken refund: it pays out before zeroing the contribution
contract VulnerableCrowdfunding is Crowdfunding {
    constructor(ICreatorRegistry registry_, IRewardToken rewardToken_, uint256 rewardRate_, address admin)
        Crowdfunding(registry_, rewardToken_, rewardRate_, admin)
    {}

    function refund(uint256 id) external override {
        _requireState(id, State.Failed);
        uint256 amount = _contributions[id][msg.sender];
        if (amount == 0) revert NothingToRefund(id, msg.sender);

        _send(msg.sender, amount);

        _contributions[id][msg.sender] = 0;
        emit Refunded(id, msg.sender, amount);
    }
}
