// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

import { ConsensusValidatorEntrypoint } from
  '../../../src/hub/consensus-layer/ConsensusValidatorEntrypoint.sol';
import { IConsensusValidatorEntrypoint } from
  '../../../src/interfaces/hub/consensus-layer/IConsensusValidatorEntrypoint.sol';
import { StdError } from '../../../src/lib/StdError.sol';
import { Toolkit } from '../../util/Toolkit.sol';

contract ConsensusValidatorEntrypointTest is Toolkit {
  address owner = makeAddr('owner');
  address permittedCaller = makeAddr('permittedCaller');
  address unpermittedCaller = makeAddr('unpermittedCaller');

  ConsensusValidatorEntrypoint entrypoint;

  // Fixture values
  address constant VAL_ADDR = address(0xBEEF);
  address constant COLLATERAL_OWNER = address(0xCAFE);
  bytes32 constant NODE_KEY = bytes32(uint256(0xDEAD));
  bytes BLS_KEY;

  function setUp() public {
    entrypoint = ConsensusValidatorEntrypoint(
      _proxy(
        address(new ConsensusValidatorEntrypoint()),
        abi.encodeCall(ConsensusValidatorEntrypoint.initialize, (owner))
      )
    );

    vm.prank(owner);
    entrypoint.setPermittedCaller(permittedCaller, true);

    BLS_KEY = new bytes(48);
    // fill with non-zero data
    for (uint256 i = 0; i < 48; i++) {
      BLS_KEY[i] = bytes1(uint8(i + 1));
    }
  }

  // ============================= registerValidatorV2 happy path ============================= //

  function test_registerValidatorV2_emitsEvent() public {
    uint256 amount = 1000 gwei;

    vm.deal(permittedCaller, amount);
    vm.prank(permittedCaller);

    vm.expectEmit(true, true, false, true);
    emit IConsensusValidatorEntrypoint.MsgRegisterValidatorV2(
      VAL_ADDR, NODE_KEY, BLS_KEY, COLLATERAL_OWNER, amount / 1 gwei
    );

    entrypoint.registerValidatorV2{ value: amount }(VAL_ADDR, NODE_KEY, BLS_KEY, COLLATERAL_OWNER);
  }

  function test_registerValidatorV2_setsBoundFlag() public {
    uint256 amount = 1000 gwei;
    assertFalse(entrypoint.isSummitOnboardingBound(VAL_ADDR));

    vm.deal(permittedCaller, amount);
    vm.prank(permittedCaller);
    entrypoint.registerValidatorV2{ value: amount }(VAL_ADDR, NODE_KEY, BLS_KEY, COLLATERAL_OWNER);

    assertTrue(entrypoint.isSummitOnboardingBound(VAL_ADDR));
  }

  function test_registerValidatorV2_burnsValue() public {
    uint256 amount = 1000 gwei;
    uint256 deadBalanceBefore = address(0).balance;

    vm.deal(permittedCaller, amount);
    vm.prank(permittedCaller);
    entrypoint.registerValidatorV2{ value: amount }(VAL_ADDR, NODE_KEY, BLS_KEY, COLLATERAL_OWNER);

    assertEq(address(0).balance, deadBalanceBefore + amount);
    assertEq(address(entrypoint).balance, 0);
  }

  // ============================= registerValidatorV2 auth checks ============================= //

  function test_registerValidatorV2_revert_notPermittedCaller() public {
    uint256 amount = 1000 gwei;
    vm.deal(unpermittedCaller, amount);
    vm.prank(unpermittedCaller);
    vm.expectRevert(_errUnauthorized());
    entrypoint.registerValidatorV2{ value: amount }(VAL_ADDR, NODE_KEY, BLS_KEY, COLLATERAL_OWNER);
  }

  // ============================= registerValidatorV2 input validation ============================= //

  function test_registerValidatorV2_revert_zeroCollateralOwner() public {
    uint256 amount = 1000 gwei;
    vm.deal(permittedCaller, amount);
    vm.prank(permittedCaller);
    vm.expectRevert(abi.encodeWithSelector(StdError.ZeroAddress.selector, 'initialCollateralOwner'));
    entrypoint.registerValidatorV2{ value: amount }(VAL_ADDR, NODE_KEY, BLS_KEY, address(0));
  }

  function test_registerValidatorV2_revert_zeroNodeKey() public {
    uint256 amount = 1000 gwei;
    vm.deal(permittedCaller, amount);
    vm.prank(permittedCaller);
    vm.expectRevert(_errInvalidParameter('nodeKey'));
    entrypoint.registerValidatorV2{ value: amount }(VAL_ADDR, bytes32(0), BLS_KEY, COLLATERAL_OWNER);
  }

  function test_registerValidatorV2_revert_shortBlsKey() public {
    uint256 amount = 1000 gwei;
    bytes memory shortKey = new bytes(47);
    vm.deal(permittedCaller, amount);
    vm.prank(permittedCaller);
    vm.expectRevert(_errInvalidParameter('blsKey'));
    entrypoint.registerValidatorV2{ value: amount }(VAL_ADDR, NODE_KEY, shortKey, COLLATERAL_OWNER);
  }

  function test_registerValidatorV2_revert_longBlsKey() public {
    uint256 amount = 1000 gwei;
    bytes memory longKey = new bytes(49);
    vm.deal(permittedCaller, amount);
    vm.prank(permittedCaller);
    vm.expectRevert(_errInvalidParameter('blsKey'));
    entrypoint.registerValidatorV2{ value: amount }(VAL_ADDR, NODE_KEY, longKey, COLLATERAL_OWNER);
  }

  function test_registerValidatorV2_revert_zeroValue() public {
    vm.prank(permittedCaller);
    vm.expectRevert(_errInvalidParameter('msg.value'));
    entrypoint.registerValidatorV2{ value: 0 }(VAL_ADDR, NODE_KEY, BLS_KEY, COLLATERAL_OWNER);
  }

  function test_registerValidatorV2_revert_nonGweiAlignedValue() public {
    uint256 amount = 1000 gwei + 1; // not aligned to gwei
    vm.deal(permittedCaller, amount);
    vm.prank(permittedCaller);
    vm.expectRevert(_errInvalidParameter('msg.value'));
    entrypoint.registerValidatorV2{ value: amount }(VAL_ADDR, NODE_KEY, BLS_KEY, COLLATERAL_OWNER);
  }

  // ============================= binding guard — duplicate/conflict rejection ============================= //

  function test_registerValidatorV2_revert_duplicateBinding() public {
    uint256 amount = 1000 gwei;

    vm.deal(permittedCaller, amount * 2);
    vm.prank(permittedCaller);
    entrypoint.registerValidatorV2{ value: amount }(VAL_ADDR, NODE_KEY, BLS_KEY, COLLATERAL_OWNER);

    // second call for same valAddr must revert — even with different keys
    bytes32 differentNodeKey = bytes32(uint256(0xF00D));
    vm.prank(permittedCaller);
    vm.expectRevert(
      IConsensusValidatorEntrypoint.IConsensusValidatorEntrypoint__SummitOnboardingAlreadyBound.selector
    );
    entrypoint.registerValidatorV2{ value: amount }(VAL_ADDR, differentNodeKey, BLS_KEY, COLLATERAL_OWNER);
  }

  function test_registerValidatorV2_differentValidators_eachBoundIndependently() public {
    address valAddr2 = makeAddr('valAddr2');
    uint256 amount = 1000 gwei;

    vm.deal(permittedCaller, amount * 2);

    vm.prank(permittedCaller);
    entrypoint.registerValidatorV2{ value: amount }(VAL_ADDR, NODE_KEY, BLS_KEY, COLLATERAL_OWNER);

    bytes32 nodeKey2 = bytes32(uint256(0xF00D));
    vm.prank(permittedCaller);
    entrypoint.registerValidatorV2{ value: amount }(valAddr2, nodeKey2, BLS_KEY, COLLATERAL_OWNER);

    assertTrue(entrypoint.isSummitOnboardingBound(VAL_ADDR));
    assertTrue(entrypoint.isSummitOnboardingBound(valAddr2));
  }

}
