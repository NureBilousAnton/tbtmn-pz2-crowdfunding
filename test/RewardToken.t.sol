// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {Base} from "./Base.t.sol";

contract RewardTokenTest is Base {
    function test_Metadata() public view {
        assertEq(token.name(), "Crowd Reward");
        assertEq(token.symbol(), "CRWD");
        assertEq(token.decimals(), 18);
    }

    function test_MinterMints() public {
        vm.prank(address(crowdfunding));
        token.mint(alice, 5 ether);

        assertEq(token.balanceOf(alice), 5 ether);
        assertEq(token.totalSupply(), 5 ether);
    }

    function test_RevertWhen_MintByNonMinter() public {
        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, admin, token.MINTER_ROLE())
        );
        vm.prank(admin);
        token.mint(admin, 1 ether);
    }
}
