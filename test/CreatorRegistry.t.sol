// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {CreatorRegistry} from "../src/CreatorRegistry.sol";
import {ICreatorRegistry} from "../src/interfaces/ICreatorRegistry.sol";
import {Base} from "./Base.t.sol";

contract CreatorRegistryTest is Base {
    function test_ConstructorRejectsZeroAdmin() public {
        vm.expectRevert(ICreatorRegistry.ZeroAddress.selector);
        new CreatorRegistry(address(0));
    }

    function test_ApproveStoresRecordAndEmits() public {
        vm.expectEmit(address(registry));
        emit ICreatorRegistry.CreatorApproved(alice, "Alice", admin);

        vm.prank(admin);
        registry.approveCreator(alice, "Alice");

        ICreatorRegistry.Creator memory record = registry.creatorOf(alice);
        assertEq(record.name, "Alice");
        assertEq(record.approvedAt, block.timestamp);
        assertTrue(record.active);
        assertTrue(registry.isCreator(alice));
        assertEq(registry.creatorCount(), 2);
    }

    function test_ReapproveRenamesWithoutDuplicate() public {
        vm.startPrank(admin);
        registry.revokeCreator(creator);
        registry.approveCreator(creator, "Renamed");
        vm.stopPrank();

        assertEq(registry.creatorCount(), 1);
        assertEq(registry.creatorOf(creator).name, "Renamed");
        assertTrue(registry.isCreator(creator));
    }

    function test_RevokeEmitsAndDeactivates() public {
        vm.expectEmit(address(registry));
        emit ICreatorRegistry.CreatorRevoked(creator, admin);

        vm.prank(admin);
        registry.revokeCreator(creator);

        assertFalse(registry.isCreator(creator));
        assertEq(registry.creatorOf(creator).name, "Creator");
    }

    function test_RevertWhen_ApproveByNonModerator() public {
        vm.expectRevert(
            abi.encodeWithSelector(
                IAccessControl.AccessControlUnauthorizedAccount.selector, stranger, registry.MODERATOR_ROLE()
            )
        );
        vm.prank(stranger);
        registry.approveCreator(stranger, "Me");
    }

    function test_RevertWhen_ApproveZeroAddress() public {
        vm.expectRevert(ICreatorRegistry.ZeroAddress.selector);
        vm.prank(admin);
        registry.approveCreator(address(0), "Nobody");
    }

    function test_RevertWhen_ApproveEmptyName() public {
        vm.expectRevert(ICreatorRegistry.EmptyName.selector);
        vm.prank(admin);
        registry.approveCreator(alice, "");
    }

    function test_RevertWhen_RevokeNotApproved() public {
        vm.expectRevert(abi.encodeWithSelector(ICreatorRegistry.NotApproved.selector, alice));
        vm.prank(admin);
        registry.revokeCreator(alice);
    }

    function test_RevertWhen_RevokeByNonModerator() public {
        vm.expectRevert(
            abi.encodeWithSelector(
                IAccessControl.AccessControlUnauthorizedAccount.selector, stranger, registry.MODERATOR_ROLE()
            )
        );
        vm.prank(stranger);
        registry.revokeCreator(creator);
    }

    function test_GetCreatorsPages() public {
        vm.startPrank(admin);
        registry.approveCreator(alice, "Alice");
        registry.approveCreator(bob, "Bob");
        vm.stopPrank();

        (address[] memory first, ICreatorRegistry.Creator[] memory firstRecords) = registry.getCreators(0, 2);
        assertEq(first.length, 2);
        assertEq(first[0], creator);
        assertEq(firstRecords[1].name, "Alice");

        (address[] memory last,) = registry.getCreators(2, 2);
        assertEq(last.length, 1);
        assertEq(last[0], bob);

        (address[] memory none,) = registry.getCreators(5, 2);
        assertEq(none.length, 0);
    }
}
