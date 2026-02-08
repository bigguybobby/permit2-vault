// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title Permit2Vault — Gasless EIP-2612 permit deposits + withdrawals
interface IERC20Permit {
    function permit(address owner, address spender, uint256 value, uint256 deadline, uint8 v, bytes32 r, bytes32 s) external;
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function transfer(address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

contract Permit2Vault {
    mapping(address => mapping(address => uint256)) public balances; // token => user => amount
    mapping(address => bool) public supportedTokens;
    address public owner;
    bool public paused;

    event Deposited(address indexed token, address indexed user, uint256 amount);
    event DepositedWithPermit(address indexed token, address indexed user, uint256 amount);
    event Withdrawn(address indexed token, address indexed user, uint256 amount);
    event TokenAdded(address indexed token);
    event TokenRemoved(address indexed token);
    event Paused(bool state);

    modifier onlyOwner() { require(msg.sender == owner, "not owner"); _; }
    modifier whenNotPaused() { require(!paused, "paused"); _; }

    constructor(address[] memory _tokens) {
        owner = msg.sender;
        for (uint256 i; i < _tokens.length; i++) {
            require(_tokens[i] != address(0), "zero token");
            supportedTokens[_tokens[i]] = true;
            emit TokenAdded(_tokens[i]);
        }
    }

    /// @notice Deposit with prior approval
    function deposit(address _token, uint256 _amount) external whenNotPaused {
        require(supportedTokens[_token], "unsupported token");
        require(_amount > 0, "zero amount");
        require(IERC20Permit(_token).transferFrom(msg.sender, address(this), _amount), "transfer failed");
        balances[_token][msg.sender] += _amount;
        emit Deposited(_token, msg.sender, _amount);
    }

    /// @notice Gasless deposit: permit + deposit in one tx
    function depositWithPermit(
        address _token, uint256 _amount, uint256 _deadline,
        uint8 _v, bytes32 _r, bytes32 _s
    ) external whenNotPaused {
        require(supportedTokens[_token], "unsupported token");
        require(_amount > 0, "zero amount");

        IERC20Permit(_token).permit(msg.sender, address(this), _amount, _deadline, _v, _r, _s);
        require(IERC20Permit(_token).transferFrom(msg.sender, address(this), _amount), "transfer failed");
        balances[_token][msg.sender] += _amount;
        emit DepositedWithPermit(_token, msg.sender, _amount);
    }

    /// @notice Withdraw tokens
    function withdraw(address _token, uint256 _amount) external whenNotPaused {
        require(_amount > 0, "zero amount");
        require(balances[_token][msg.sender] >= _amount, "insufficient");
        balances[_token][msg.sender] -= _amount;
        require(IERC20Permit(_token).transfer(msg.sender, _amount), "transfer failed");
        emit Withdrawn(_token, msg.sender, _amount);
    }

    // ─── Admin ───────────────────────────────────────────────────────
    function addToken(address _token) external onlyOwner {
        require(_token != address(0), "zero token");
        require(!supportedTokens[_token], "already supported");
        supportedTokens[_token] = true;
        emit TokenAdded(_token);
    }

    function removeToken(address _token) external onlyOwner {
        require(supportedTokens[_token], "not supported");
        supportedTokens[_token] = false;
        emit TokenRemoved(_token);
    }

    function setPaused(bool _paused) external onlyOwner {
        paused = _paused;
        emit Paused(_paused);
    }

    function vaultBalance(address _token) external view returns (uint256) {
        return IERC20Permit(_token).balanceOf(address(this));
    }
}
