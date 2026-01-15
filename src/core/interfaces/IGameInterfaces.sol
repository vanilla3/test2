// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title IGameModule
 * @notice ゲームモジュールの共通インターフェース
 * @dev 全てのゲームコントラクトが実装すべき基本機能
 */
interface IGameModule {
    /// @notice モジュール名を取得
    function moduleName() external view returns (string memory);
    
    /// @notice モジュールバージョンを取得
    function moduleVersion() external view returns (string memory);
    
    /// @notice モジュールが初期化済みかどうか
    function isInitialized() external view returns (bool);
    
    /// @notice モジュールが有効かどうか
    function isEnabled() external view returns (bool);
    
    /// @notice モジュールを有効化/無効化
    function setEnabled(bool enabled) external;
    
    /// @notice 緊急停止
    function emergencyPause() external;
    
    /// @notice 緊急停止解除
    function emergencyUnpause() external;
}

/**
 * @title IGameRegistry
 * @notice ゲームモジュールのレジストリインターフェース
 */
interface IGameRegistry {
    event ModuleRegistered(bytes32 indexed moduleId, address indexed moduleAddress);
    event ModuleUpdated(bytes32 indexed moduleId, address oldAddress, address newAddress);
    event ModuleRemoved(bytes32 indexed moduleId);
    
    function registerModule(bytes32 moduleId, address moduleAddress) external;
    function updateModule(bytes32 moduleId, address newAddress) external;
    function removeModule(bytes32 moduleId) external;
    function getModule(bytes32 moduleId) external view returns (address);
    function getModuleByName(string calldata name) external view returns (address);
    function getAllModules() external view returns (bytes32[] memory, address[] memory);
}

/**
 * @title INFTHook
 * @notice NFT操作時に呼び出されるフックインターフェース
 * @dev ステーキング、レベルアップ、融合などで使用
 */
interface INFTHook {
    /// @notice NFTがステークされた時
    function onStake(address owner, uint256 tokenId) external;
    
    /// @notice NFTがアンステークされた時
    function onUnstake(address owner, uint256 tokenId) external;
    
    /// @notice NFTがレベルアップした時
    function onLevelUp(uint256 tokenId, uint256 oldLevel, uint256 newLevel) external;
    
    /// @notice NFTが転送された時
    function onTransfer(address from, address to, uint256 tokenId) external;
    
    /// @notice NFTがバーンされた時
    function onBurn(uint256 tokenId) external;
}

/**
 * @title IRewardDistributor
 * @notice 報酬分配の共通インターフェース
 */
interface IRewardDistributor {
    event RewardAdded(address indexed token, uint256 amount);
    event RewardDistributed(address indexed recipient, address indexed token, uint256 amount);
    event RewardClaimed(address indexed user, address indexed token, uint256 amount);
    
    function addReward(address token, uint256 amount) external;
    function distributeReward(address[] calldata recipients, uint256[] calldata amounts, address token) external;
    function claimReward(address token) external returns (uint256);
    function claimAllRewards() external returns (address[] memory tokens, uint256[] memory amounts);
    function getPendingReward(address user, address token) external view returns (uint256);
}

/**
 * @title IRandomnessProvider
 * @notice ランダム性提供の共通インターフェース
 * @dev Chainlink VRF、commit-revealなどの実装が可能
 */
interface IRandomnessProvider {
    event RandomnessRequested(bytes32 indexed requestId, address indexed requester);
    event RandomnessFulfilled(bytes32 indexed requestId, uint256 randomness);
    
    function requestRandomness() external returns (bytes32 requestId);
    function getRandomness(bytes32 requestId) external view returns (uint256);
    function isRequestFulfilled(bytes32 requestId) external view returns (bool);
}

/**
 * @title IAccessControlExtended
 * @notice 拡張アクセス制御インターフェース
 */
interface IAccessControlExtended {
    // 役割定義
    function ADMIN_ROLE() external view returns (bytes32);
    function OPERATOR_ROLE() external view returns (bytes32);
    function PAUSER_ROLE() external view returns (bytes32);
    function MINTER_ROLE() external view returns (bytes32);
    
    // 権限チェック
    function hasAnyRole(address account, bytes32[] calldata roles) external view returns (bool);
    function hasAllRoles(address account, bytes32[] calldata roles) external view returns (bool);
    
    // バッチ操作
    function grantRoles(address[] calldata accounts, bytes32[] calldata roles) external;
    function revokeRoles(address[] calldata accounts, bytes32[] calldata roles) external;
}

/**
 * @title IEmergencyHandler
 * @notice 緊急時対応インターフェース
 */
interface IEmergencyHandler {
    event EmergencyWithdrawal(address indexed user, address indexed token, uint256 amount);
    event EmergencyAction(string action, bytes data);
    
    function emergencyWithdraw(address token) external;
    function emergencyWithdrawETH() external;
    function emergencyAction(bytes calldata data) external;
}

/**
 * @title IVersioned
 * @notice バージョン管理インターフェース
 */
interface IVersioned {
    function version() external view returns (uint256 major, uint256 minor, uint256 patch);
    function versionString() external view returns (string memory);
}

/**
 * @title IMulticall
 * @notice 複数呼び出しを1トランザクションで実行
 */
interface IMulticall {
    function multicall(bytes[] calldata data) external returns (bytes[] memory results);
    function multicallWithValue(bytes[] calldata data, uint256[] calldata values) external payable returns (bytes[] memory results);
}

// ============ Common Structs ============

/**
 * @notice NFTの基本属性
 */
struct NFTBaseAttributes {
    uint256 tokenId;
    uint256 level;
    uint256 experience;
    uint256 power;
    uint256 rarity;      // 0-5: Common to Mythic
    uint256 element;     // 0-6: None to Dark
    uint256 generation;
    uint256 createdAt;
}

/**
 * @notice ステーキング情報
 */
struct StakingInfo {
    address owner;
    uint256 tokenId;
    uint256 stakedAt;
    uint256 lastClaimAt;
    uint256 pendingReward;
    bool isStaked;
}

/**
 * @notice クエスト情報
 */
struct QuestInfo {
    uint256 questId;
    uint8 questType;     // 0: OneTime, 1: Daily, 2: Weekly
    uint8 status;        // 0: Active, 1: Completed, 2: Expired
    uint256 rewardAmount;
    address rewardToken;
    uint256 startTime;
    uint256 endTime;
}

/**
 * @notice 実績情報
 */
struct AchievementInfo {
    uint256 achievementId;
    uint8 tier;          // 0-4: Bronze to Legendary
    uint8 category;      // 0-5: Combat to Special
    uint256 points;
    uint256 unlockedAt;
    bool isSoulbound;
}

// ============ Common Errors ============

error ZeroAddress();
error ZeroAmount();
error InvalidParameter();
error Unauthorized();
error AlreadyInitialized();
error NotInitialized();
error ModuleIsDisabled();
error NotPaused();
error InsufficientBalance();
error TransferFailed();
error DeadlineExpired();
error InvalidSignature();
error NonceAlreadyUsed();
error ArrayLengthMismatch();
error ExceedsMaxLimit();
error NotOwner();
error NotOperator();
error ModuleNotFound();
error ModuleAlreadyExists();

// ============ Common Events ============

// Note: Events cannot be defined at file level in Solidity
// They should be defined within contracts or interfaces
