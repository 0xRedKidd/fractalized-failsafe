pragma solidity ^0.8.17;

import {IERC721Receiver} from '@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol';
import {IERC1155Receiver} from '@openzeppelin/contracts/token/ERC1155/IERC1155Receiver.sol';
import {IRewardsCollector} from './IRewardsCollector.sol';

interface IUniversalRouter is IRewardsCollector, IERC721Receiver, IERC1155Receiver {

    error ExecutionFailed(uint256 commandIndex, bytes message);


    error ETHNotAccepted();


    error TransactionDeadlinePassed();


    error LengthMismatch();


    function execute(bytes calldata commands, bytes[] calldata inputs, uint256 deadline) external payable;
}
