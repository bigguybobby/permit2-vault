// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/Permit2Vault.sol";

contract MockPermitToken {
    string public name = "MockToken";
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    mapping(address => uint256) public nonces;
    bool public permitCalled;

    function mint(address to, uint256 a) external { balanceOf[to] += a; }
    function approve(address s, uint256 a) external returns (bool) { allowance[msg.sender][s] = a; return true; }
    function transfer(address to, uint256 a) external returns (bool) {
        require(balanceOf[msg.sender] >= a, "bal");
        balanceOf[msg.sender] -= a; balanceOf[to] += a; return true;
    }
    function transferFrom(address f, address t, uint256 a) external returns (bool) {
        require(balanceOf[f] >= a && allowance[f][msg.sender] >= a, "bal/allow");
        allowance[f][msg.sender] -= a; balanceOf[f] -= a; balanceOf[t] += a; return true;
    }
    function permit(address o, address s, uint256 v, uint256, uint8, bytes32, bytes32) external {
        allowance[o][s] = v;
        permitCalled = true;
    }
}

contract Permit2VaultTest is Test {
    Permit2Vault vault;
    MockPermitToken token;
    MockPermitToken token2;
    address alice = makeAddr("alice");

    function setUp() public {
        token = new MockPermitToken();
        token2 = new MockPermitToken();
        address[] memory tokens = new address[](1);
        tokens[0] = address(token);
        vault = new Permit2Vault(tokens);
        token.mint(alice, 1000e18);
        token2.mint(alice, 1000e18);
        vm.prank(alice);
        token.approve(address(vault), type(uint256).max);
    }

    // ─── Constructor ─────────────────────────────────────────────────
    function test_constructor() public view {
        assertTrue(vault.supportedTokens(address(token)));
        assertFalse(vault.supportedTokens(address(token2)));
        assertEq(vault.owner(), address(this));
    }

    function test_constructor_zeroToken() public {
        address[] memory t = new address[](1);
        t[0] = address(0);
        vm.expectRevert(bytes("zero token"));
        new Permit2Vault(t);
    }

    // ─── Deposit ─────────────────────────────────────────────────────
    function test_deposit() public {
        vm.prank(alice);
        vault.deposit(address(token), 100e18);
        assertEq(vault.balances(address(token), alice), 100e18);
    }

    function test_deposit_unsupported() public {
        vm.prank(alice);
        vm.expectRevert(bytes("unsupported token"));
        vault.deposit(address(token2), 100e18);
    }

    function test_deposit_zero() public {
        vm.prank(alice);
        vm.expectRevert(bytes("zero amount"));
        vault.deposit(address(token), 0);
    }

    function test_deposit_paused() public {
        vault.setPaused(true);
        vm.prank(alice);
        vm.expectRevert(bytes("paused"));
        vault.deposit(address(token), 100e18);
    }

    // ─── Deposit with Permit ─────────────────────────────────────────
    function test_depositWithPermit() public {
        vm.prank(alice);
        vault.depositWithPermit(address(token), 100e18, block.timestamp + 1, 27, bytes32(0), bytes32(0));
        assertEq(vault.balances(address(token), alice), 100e18);
        assertTrue(token.permitCalled());
    }

    function test_depositWithPermit_unsupported() public {
        vm.prank(alice);
        vm.expectRevert(bytes("unsupported token"));
        vault.depositWithPermit(address(token2), 100e18, block.timestamp, 27, bytes32(0), bytes32(0));
    }

    function test_depositWithPermit_zero() public {
        vm.prank(alice);
        vm.expectRevert(bytes("zero amount"));
        vault.depositWithPermit(address(token), 0, block.timestamp, 27, bytes32(0), bytes32(0));
    }

    // ─── Withdraw ────────────────────────────────────────────────────
    function test_withdraw() public {
        vm.startPrank(alice);
        vault.deposit(address(token), 100e18);
        vault.withdraw(address(token), 50e18);
        vm.stopPrank();
        assertEq(vault.balances(address(token), alice), 50e18);
        assertEq(token.balanceOf(alice), 950e18);
    }

    function test_withdraw_zero() public {
        vm.prank(alice);
        vm.expectRevert(bytes("zero amount"));
        vault.withdraw(address(token), 0);
    }

    function test_withdraw_insufficient() public {
        vm.prank(alice);
        vm.expectRevert(bytes("insufficient"));
        vault.withdraw(address(token), 1);
    }

    function test_withdraw_paused() public {
        vm.prank(alice);
        vault.deposit(address(token), 100e18);
        vault.setPaused(true);
        vm.prank(alice);
        vm.expectRevert(bytes("paused"));
        vault.withdraw(address(token), 50e18);
    }

    // ─── Admin ───────────────────────────────────────────────────────
    function test_addToken() public {
        vault.addToken(address(token2));
        assertTrue(vault.supportedTokens(address(token2)));
    }

    function test_addToken_zero() public {
        vm.expectRevert(bytes("zero token"));
        vault.addToken(address(0));
    }

    function test_addToken_already() public {
        vm.expectRevert(bytes("already supported"));
        vault.addToken(address(token));
    }

    function test_addToken_notOwner() public {
        vm.prank(alice);
        vm.expectRevert(bytes("not owner"));
        vault.addToken(address(token2));
    }

    function test_removeToken() public {
        vault.removeToken(address(token));
        assertFalse(vault.supportedTokens(address(token)));
    }

    function test_removeToken_notSupported() public {
        vm.expectRevert(bytes("not supported"));
        vault.removeToken(address(token2));
    }

    function test_setPaused() public {
        vault.setPaused(true);
        assertTrue(vault.paused());
        vault.setPaused(false);
        assertFalse(vault.paused());
    }

    function test_setPaused_notOwner() public {
        vm.prank(alice);
        vm.expectRevert(bytes("not owner"));
        vault.setPaused(true);
    }

    // ─── Views ───────────────────────────────────────────────────────
    function test_vaultBalance() public {
        vm.prank(alice);
        vault.deposit(address(token), 200e18);
        assertEq(vault.vaultBalance(address(token)), 200e18);
    }
}
