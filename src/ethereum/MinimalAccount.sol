// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IAccount} from "lib/account-abstraction/contracts/interfaces/IAccount.sol";
import {PackedUserOperation} from "lib/account-abstraction/contracts/interfaces/PackedUserOperation.sol";
import {Ownable} from "lib/openzeppelin-contracts/contracts/access/Ownable.sol";
import {MessageHashUtils} from "lib/openzeppelin-contracts/contracts/utils/cryptography/MessageHashUtils.sol";
import {ECDSA} from "lib/openzeppelin-contracts/contracts/utils/cryptography/ECDSA.sol";
import {SIG_VALIDATION_FAILED, SIG_VALIDATION_SUCCESS} from "lib/account-abstraction/contracts/core/Helpers.sol";
import {IEntryPoint} from "lib/account-abstraction/contracts/interfaces/IEntryPoint.sol";

contract MinimalAccount is IAccount, Ownable {
    /*///////////////////////////////////////////////////££
                    State variables
    /////////////////////////////////////////////////// */

    IEntryPoint private immutable i_entryPoint;

    /*///////////////////////////////////////////////////££
                         Errors
    /////////////////////////////////////////////////// */

    error MinimalAccount__CallerIsNotEntryPoint();
    error MinimalAccount__CallerIsNotEntryPointOrOwner();
    error MinimalAccount__InvalidSignature();
    error MinimalAccount__InsufficientFunds();
    error MinimalAccount__CallFailed(bytes result);

    /*///////////////////////////////////////////////////££
                         Modifiers
    /////////////////////////////////////////////////// */

    modifier requiresEntryPoint() {
        if (msg.sender != address(i_entryPoint)) {
            revert MinimalAccount__CallerIsNotEntryPoint();
        }
        _;
    }

    modifier requireEntryPointOrOwner() {
        if (msg.sender != address(i_entryPoint) && msg.sender != owner()) {
            revert MinimalAccount__CallerIsNotEntryPointOrOwner();
        }
        _;
    }

    /*///////////////////////////////////////////////////££
                    Functions
    /////////////////////////////////////////////////// */

    constructor(address entryPoint) Ownable(msg.sender) {
        i_entryPoint = IEntryPoint(entryPoint);
    }

    receive() external payable {}

    /*///////////////////////////////////////////////////££
                    External functions
    /////////////////////////////////////////////////// */
    /* @dev Executes a transaction from the account.
     * @param dest The destination address of the transaction.
     * @param value The value (in wei) to send with the transaction.
     * @param functionData The data payload of the transaction.
     */
    function execute(address dest, uint256 value, bytes calldata functionData) external requireEntryPointOrOwner {
        (bool success, bytes memory result) = dest.call{value: value}(functionData);
        if (!success) {
            revert MinimalAccount__CallFailed(result);
        }
    }

    /* @dev Validates a user operation.
     * @param userOp The packed user operation to validate.
     * @param userOpHash The hash of the user operation.
     * @param missingAccountFunds The amount of funds missing for the account.
     * @return validationData The result of the validation.
     */
    function validateUserOp(PackedUserOperation calldata userOp, bytes32 userOpHash, uint256 missingAccountFunds)
        external
        requiresEntryPoint
        returns (uint256 validationData)
    {
        validationData = _validateSignature(userOp, userOpHash);

        _payPrefund(missingAccountFunds);
    }

    /*///////////////////////////////////////////////////££
                    Internal functions
    /////////////////////////////////////////////////// */

    /* @dev Validates the signature of a user operation.
     * @param userOp The packed user operation to validate.
     * @param userOpHash The hash of the user operation.
     * @return validationData The result of the signature validation.
     */
    function _validateSignature(PackedUserOperation calldata userOp, bytes32 userOpHash)
        internal
        view
        returns (uint256)
    {
        bytes32 signedMessageHash = MessageHashUtils.toEthSignedMessageHash(userOpHash);
        address signer = ECDSA.recover(signedMessageHash, userOp.signature);

        if (signer != owner()) {
            return SIG_VALIDATION_FAILED;
        }
        return SIG_VALIDATION_SUCCESS;
    }

    /* @dev Pays the missing account funds to the entry point.
     * @param missingAccountFunds The amount of funds missing for the account.
     */
    function _payPrefund(uint256 missingAccountFunds) internal {
        if (missingAccountFunds > 0) {
            if (missingAccountFunds != 0) {
                (bool success,) = payable(msg.sender).call{value: missingAccountFunds, gas: type(uint256).max}("");
                (success);
            }
        }
    }

    /*///////////////////////////////////////////////////££
                    Getter functions
    /////////////////////////////////////////////////// */

    /* @dev Returns the entry point associated with the account.
     * @return The entry point contract.
     */
    function getEntryPoint() public view returns (IEntryPoint) {
        return i_entryPoint;
    }
}
