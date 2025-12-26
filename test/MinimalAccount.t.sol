// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console} from "lib/forge-std/src/Test.sol";
import {MinimalAccount} from "src/ethereum/MinimalAccount.sol";
import {DeployMinimal} from "script/DeployMinimal.s.sol";
import {HelperConfig} from "script/HelperConfig.s.sol";
import {ERC20Mock} from "lib/openzeppelin-contracts/contracts/mocks/token/ERC20Mock.sol";
import {SendPackedUserOp} from "script/SendPackedUserOp.s.sol";
import {ECDSA} from "lib/openzeppelin-contracts/contracts/utils/cryptography/ECDSA.sol";
import {PackedUserOperation} from "lib/account-abstraction/contracts/interfaces/PackedUserOperation.sol";
import {IEntryPoint} from "lib/account-abstraction/contracts/interfaces/IEntryPoint.sol";
import {MessageHashUtils} from "lib/openzeppelin-contracts/contracts/utils/cryptography/MessageHashUtils.sol";

contract MinimalAccountTest is Test {
    using MessageHashUtils for bytes32;
    HelperConfig public config;
    MinimalAccount public minimalAccount;
    ERC20Mock public usdc;
    SendPackedUserOp public senderUserOp;

    uint256 constant INITIAL_BALANCE = 10 ether;
    uint256 constant AMOUNT = 1 ether;

    address randomUser = makeAddr("random user");

    function setUp() public {
        DeployMinimal deployer = new DeployMinimal();
        (config, minimalAccount) = deployer.deployMinimalAccount();
        usdc = new ERC20Mock();
        senderUserOp = new SendPackedUserOp();
    }

    function testOwnerCanExecute() public {
        // Arrange
        assertEq(usdc.balanceOf(address(minimalAccount)), 0);
        address dest = address(usdc);
        uint256 value = 0;
        bytes memory data = abi.encodeWithSelector(ERC20Mock.mint.selector, address(minimalAccount), AMOUNT);
        // Act
        vm.deal(minimalAccount.owner(), INITIAL_BALANCE);
        vm.prank(minimalAccount.owner());
        minimalAccount.execute(dest, value, data);

        // Assert
        assertEq(usdc.balanceOf(address(minimalAccount)), AMOUNT);
    }

    function testNonOwnerCannotExecute() public {
        // Arrange
        address dest = address(usdc);
        uint256 value = 0;
        bytes memory data = abi.encodeWithSelector(ERC20Mock.mint.selector, address(minimalAccount), AMOUNT);
        // Act
        vm.deal(address(1), INITIAL_BALANCE);
        vm.prank(address(1));
        // Assert
        vm.expectRevert(MinimalAccount.MinimalAccount__CallerIsNotEntryPointOrOwner.selector);
        minimalAccount.execute(dest, value, data);
    }

    function testRecoverSignedOp() public {
        // Arrange
        assertEq(usdc.balanceOf(address(minimalAccount)), 0);
        address dest = address(usdc);
        uint256 value = 0;
        bytes memory data = abi.encodeWithSelector(ERC20Mock.mint.selector, address(minimalAccount), AMOUNT);

        bytes memory executeCallData = abi.encodeWithSelector(MinimalAccount.execute.selector, dest, value, data);
        PackedUserOperation memory signedUserOp =
            senderUserOp.generateSignedUserOp(executeCallData, config.getConfig(), address(minimalAccount));

        bytes32 userOpHash = IEntryPoint(config.getConfig().entryPoint).getUserOpHash(signedUserOp);
        // Act

        address actualSigner = ECDSA.recover(userOpHash.toEthSignedMessageHash(), signedUserOp.signature);

        // Assert

        assertEq(actualSigner, minimalAccount.owner());
    }

    function testValidationOfUserOp() public {
        // 1. Sign User Op
        // 2. Call validate userop
        // 3. Assert the returned value is correct
        // Arrange
        assertEq(usdc.balanceOf(address(minimalAccount)), 0);
        address dest = address(usdc);
        uint256 value = 0;
        bytes memory data = abi.encodeWithSelector(ERC20Mock.mint.selector, address(minimalAccount), AMOUNT);

        bytes memory executeCallData = abi.encodeWithSelector(MinimalAccount.execute.selector, dest, value, data);
        PackedUserOperation memory signedUserOp =
            senderUserOp.generateSignedUserOp(executeCallData, config.getConfig(), address(minimalAccount));

        bytes32 userOpHash = IEntryPoint(config.getConfig().entryPoint).getUserOpHash(signedUserOp);
        uint256 missingAccountFunds = 1e18;
        // Act
        vm.prank(address(config.getConfig().entryPoint));
        uint256 validationData = minimalAccount.validateUserOp(signedUserOp, userOpHash, missingAccountFunds);
        assertEq(validationData, 0);
    }

    function entryPointCanExecuteCommand() public {
        // Arrange
        assertEq(usdc.balanceOf(address(minimalAccount)), 0);
        address dest = address(usdc);
        uint256 value = 0;
        bytes memory data = abi.encodeWithSelector(ERC20Mock.mint.selector, address(minimalAccount), AMOUNT);

        bytes memory executeCallData = abi.encodeWithSelector(MinimalAccount.execute.selector, dest, value, data);
        PackedUserOperation memory signedUserOp =
            senderUserOp.generateSignedUserOp(executeCallData, config.getConfig(), address(minimalAccount));

        // Act
        vm.deal(address(minimalAccount), INITIAL_BALANCE);
        vm.prank(randomUser);

        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = signedUserOp;
        IEntryPoint(config.getConfig().entryPoint).handleOps(ops, payable(randomUser));

        assertEq(usdc.balanceOf(address(minimalAccount)), AMOUNT);
    }
}
