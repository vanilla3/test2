// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "./interfaces/IGameInterfaces.sol";

/**
 * @title GameRegistry
 * @notice ゲームモジュールの中央レジストリ
 * @dev 全てのゲームコントラクトを管理し、相互参照を可能にする
 * 
 * アーキテクチャ:
 * ┌────────────────────────────────────────────────┐
 * │                  GameRegistry                   │
 * │  ┌──────────┬──────────┬──────────┬─────────┐  │
 * │  │  NFT     │  Staking │  Quest   │  Guild  │  │
 * │  │  Module  │  Module  │  Module  │  Module │  │
 * │  └──────────┴──────────┴──────────┴─────────┘  │
 * │  ┌──────────┬──────────┬──────────┬─────────┐  │
 * │  │  Fusion  │  Level   │ Achieve- │  Token  │  │
 * │  │  Module  │  Module  │  ment    │  Module │  │
 * │  └──────────┴──────────┴──────────┴─────────┘  │
 * └────────────────────────────────────────────────┘
 * 
 * メリット:
 * - モジュール間の疎結合
 * - ホットスワップ可能なアップグレード
 * - 一元的なアクセス制御
 * - 依存関係の管理
 */
contract GameRegistry is IGameRegistry, AccessControl, Pausable, ReentrancyGuard {
    // ============ Errors ============

    /// @notice 同一アドレスを複数の moduleId に重複登録することを防ぐ
    error ModuleAddressAlreadyRegistered();

    /// @notice moduleAddress がコントラクトではない（EOA/未デプロイ）
    error ModuleAddressNotContract();

    // ============ Constants ============
    
    bytes32 public constant ADMIN_ROLE = keccak256("ADMIN_ROLE");
    bytes32 public constant OPERATOR_ROLE = keccak256("OPERATOR_ROLE");
    bytes32 public constant UPGRADER_ROLE = keccak256("UPGRADER_ROLE");
    
    // 予約済みモジュールID
    bytes32 public constant MODULE_NFT = keccak256("NFT");
    bytes32 public constant MODULE_STAKING = keccak256("STAKING");
    bytes32 public constant MODULE_LEVEL = keccak256("LEVEL");
    bytes32 public constant MODULE_QUEST = keccak256("QUEST");
    bytes32 public constant MODULE_ACHIEVEMENT = keccak256("ACHIEVEMENT");
    bytes32 public constant MODULE_FUSION = keccak256("FUSION");
    bytes32 public constant MODULE_GUILD = keccak256("GUILD");
    bytes32 public constant MODULE_INVENTORY = keccak256("INVENTORY");
    bytes32 public constant MODULE_TOKEN = keccak256("TOKEN");
    bytes32 public constant MODULE_RANDOMNESS = keccak256("RANDOMNESS");
    
    // ============ Structs ============
    
    struct ModuleInfo {
        address moduleAddress;
        string name;
        string version;
        bool isEnabled;
        uint256 registeredAt;
        uint256 updatedAt;
    }
    
    struct ModuleDependency {
        bytes32 moduleId;
        bool isRequired;
    }
    
    // ============ State Variables ============
    
    /// @notice モジュールID => ModuleInfo
    mapping(bytes32 => ModuleInfo) public modules;
    
    /// @notice モジュールアドレス => モジュールID
    mapping(address => bytes32) public moduleAddressToId;
    
    /// @notice 登録済みモジュールIDリスト
    bytes32[] public registeredModuleIds;
    
    /// @notice モジュールの依存関係
    mapping(bytes32 => ModuleDependency[]) public moduleDependencies;
    
    /// @notice モジュール間の呼び出し許可
    mapping(bytes32 => mapping(bytes32 => bool)) public moduleCallPermissions;
    
    /// @notice グローバルフック（全モジュールに適用）
    address[] public globalHooks;
    
    /// @notice ゲーム名
    string public gameName;
    
    /// @notice ゲームバージョン
    string public gameVersion;
    
    // ============ Events ============
    
    event GameInitialized(string name, string version);
    event ModuleEnabled(bytes32 indexed moduleId);
    event ModuleDisabled(bytes32 indexed moduleId);
    event DependencyAdded(bytes32 indexed moduleId, bytes32 indexed dependencyId, bool required);
    event CallPermissionSet(bytes32 indexed caller, bytes32 indexed callee, bool allowed);
    event GlobalHookAdded(address indexed hook);
    event GlobalHookRemoved(address indexed hook);
    
    // ============ Constructor ============
    
    constructor(
        string memory _gameName,
        string memory _gameVersion,
        address admin
    ) {
        if (admin == address(0)) revert ZeroAddress();
        
        gameName = _gameName;
        gameVersion = _gameVersion;
        
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(ADMIN_ROLE, admin);
        _grantRole(OPERATOR_ROLE, admin);
        _grantRole(UPGRADER_ROLE, admin);
        
        emit GameInitialized(_gameName, _gameVersion);
    }
    
    // ============ Module Registration ============
    
    /**
     * @notice モジュールを登録
     * @param moduleId モジュールID
     * @param moduleAddress モジュールアドレス
     */
    function registerModule(
        bytes32 moduleId,
        address moduleAddress
    ) external override onlyRole(ADMIN_ROLE) {
        if (moduleAddress == address(0)) revert ZeroAddress();
        if (moduleAddress.code.length == 0) revert ModuleAddressNotContract();
        if (moduleId == bytes32(0)) revert InvalidParameter();
        if (modules[moduleId].moduleAddress != address(0)) revert ModuleAlreadyExists();
        if (moduleAddressToId[moduleAddress] != bytes32(0)) revert ModuleAddressAlreadyRegistered();
        
        // モジュール情報を取得
        string memory name = "";
        string memory version = "";
        
        try IGameModule(moduleAddress).moduleName() returns (string memory _name) {
            name = _name;
        } catch {}
        
        try IGameModule(moduleAddress).moduleVersion() returns (string memory _version) {
            version = _version;
        } catch {}
        
        modules[moduleId] = ModuleInfo({
            moduleAddress: moduleAddress,
            name: name,
            version: version,
            isEnabled: true,
            registeredAt: block.timestamp,
            updatedAt: block.timestamp
        });
        
        moduleAddressToId[moduleAddress] = moduleId;
        registeredModuleIds.push(moduleId);
        
        emit ModuleRegistered(moduleId, moduleAddress);
    }
    
    /**
     * @notice モジュールを更新
     * @param moduleId モジュールID
     * @param newAddress 新しいモジュールアドレス
     */
    function updateModule(
        bytes32 moduleId,
        address newAddress
    ) external override onlyRole(UPGRADER_ROLE) {
        if (newAddress == address(0)) revert ZeroAddress();
        if (newAddress.code.length == 0) revert ModuleAddressNotContract();
        
        ModuleInfo storage module = modules[moduleId];
        if (module.moduleAddress == address(0)) revert ModuleNotFound();

        // 既に別モジュールがこのアドレスを使用している場合は拒否
        bytes32 existingId = moduleAddressToId[newAddress];
        if (existingId != bytes32(0) && existingId != moduleId) revert ModuleAddressAlreadyRegistered();
        
        address oldAddress = module.moduleAddress;
        
        // 依存関係のチェック
        _checkDependencies(moduleId);
        
        // 古いアドレスのマッピングを削除
        delete moduleAddressToId[oldAddress];
        
        // 新しいアドレスを設定
        module.moduleAddress = newAddress;
        module.updatedAt = block.timestamp;
        moduleAddressToId[newAddress] = moduleId;
        
        // バージョン情報を更新
        try IGameModule(newAddress).moduleVersion() returns (string memory _version) {
            module.version = _version;
        } catch {}
        
        emit ModuleUpdated(moduleId, oldAddress, newAddress);
    }
    
    /**
     * @notice モジュールを削除
     * @param moduleId モジュールID
     */
    function removeModule(bytes32 moduleId) external override onlyRole(ADMIN_ROLE) {
        ModuleInfo storage module = modules[moduleId];
        if (module.moduleAddress == address(0)) revert ModuleNotFound();
        
        // 必須依存関係のチェック
        _checkRequiredDependencies(moduleId);
        
        address moduleAddress = module.moduleAddress;
        delete moduleAddressToId[moduleAddress];
        delete modules[moduleId];
        
        // 配列から削除
        for (uint256 i = 0; i < registeredModuleIds.length; i++) {
            if (registeredModuleIds[i] == moduleId) {
                registeredModuleIds[i] = registeredModuleIds[registeredModuleIds.length - 1];
                registeredModuleIds.pop();
                break;
            }
        }
        
        emit ModuleRemoved(moduleId);
    }
    
    // ============ Module Configuration ============
    
    /**
     * @notice モジュールを有効化/無効化
     */
    function setModuleEnabled(bytes32 moduleId, bool enabled) external onlyRole(OPERATOR_ROLE) {
        ModuleInfo storage module = modules[moduleId];
        if (module.moduleAddress == address(0)) revert ModuleNotFound();
        
        module.isEnabled = enabled;
        
        if (enabled) {
            emit ModuleEnabled(moduleId);
        } else {
            emit ModuleDisabled(moduleId);
        }
    }
    
    /**
     * @notice 依存関係を追加
     */
    function addDependency(
        bytes32 moduleId,
        bytes32 dependencyId,
        bool isRequired
    ) external onlyRole(ADMIN_ROLE) {
        if (modules[moduleId].moduleAddress == address(0)) revert ModuleNotFound();
        if (modules[dependencyId].moduleAddress == address(0)) revert ModuleNotFound();
        
        moduleDependencies[moduleId].push(ModuleDependency({
            moduleId: dependencyId,
            isRequired: isRequired
        }));
        
        emit DependencyAdded(moduleId, dependencyId, isRequired);
    }
    
    /**
     * @notice モジュール間呼び出し許可を設定
     */
    function setCallPermission(
        bytes32 caller,
        bytes32 callee,
        bool allowed
    ) external onlyRole(ADMIN_ROLE) {
        moduleCallPermissions[caller][callee] = allowed;
        emit CallPermissionSet(caller, callee, allowed);
    }
    
    // ============ View Functions ============
    
    /**
     * @notice モジュールアドレスを取得
     */
    function getModule(bytes32 moduleId) external view override returns (address) {
        return modules[moduleId].moduleAddress;
    }
    
    /**
     * @notice 名前でモジュールを取得
     */
    function getModuleByName(string calldata name) external view override returns (address) {
        bytes32 moduleId = keccak256(bytes(name));
        return modules[moduleId].moduleAddress;
    }
    
    /**
     * @notice 全モジュールを取得
     */
    function getAllModules() external view override returns (bytes32[] memory, address[] memory) {
        uint256 length = registeredModuleIds.length;
        address[] memory addresses = new address[](length);
        
        for (uint256 i = 0; i < length; i++) {
            addresses[i] = modules[registeredModuleIds[i]].moduleAddress;
        }
        
        return (registeredModuleIds, addresses);
    }
    
    /**
     * @notice モジュール詳細情報を取得
     */
    function getModuleInfo(bytes32 moduleId) external view returns (ModuleInfo memory) {
        return modules[moduleId];
    }
    
    /**
     * @notice モジュールが有効かつアクティブかチェック
     */
    function isModuleActive(bytes32 moduleId) external view returns (bool) {
        ModuleInfo storage module = modules[moduleId];
        return module.moduleAddress != address(0) && module.isEnabled;
    }
    
    /**
     * @notice 呼び出し許可をチェック
     */
    function canModuleCall(bytes32 caller, bytes32 callee) external view returns (bool) {
        return moduleCallPermissions[caller][callee];
    }
    
    /**
     * @notice 登録モジュール数を取得
     */
    function getModuleCount() external view returns (uint256) {
        return registeredModuleIds.length;
    }
    
    // ============ Internal Functions ============
    
    /**
     * @dev 依存関係をチェック
     */
    function _checkDependencies(bytes32 moduleId) internal view {
        ModuleDependency[] storage deps = moduleDependencies[moduleId];
        
        for (uint256 i = 0; i < deps.length; i++) {
            if (deps[i].isRequired) {
                ModuleInfo storage dep = modules[deps[i].moduleId];
                if (dep.moduleAddress == address(0) || !dep.isEnabled) {
                    revert InvalidParameter();
                }
            }
        }
    }
    
    /**
     * @dev 必須依存関係（他モジュールから依存されている）をチェック
     */
    function _checkRequiredDependencies(bytes32 moduleId) internal view {
        for (uint256 i = 0; i < registeredModuleIds.length; i++) {
            bytes32 otherId = registeredModuleIds[i];
            if (otherId == moduleId) continue;
            
            ModuleDependency[] storage deps = moduleDependencies[otherId];
            for (uint256 j = 0; j < deps.length; j++) {
                if (deps[j].moduleId == moduleId && deps[j].isRequired) {
                    revert InvalidParameter();
                }
            }
        }
    }
    
    // ============ Emergency Functions ============
    
    /**
     * @notice 全モジュールを一時停止
     */
    function pauseAll() external onlyRole(ADMIN_ROLE) {
        for (uint256 i = 0; i < registeredModuleIds.length; i++) {
            address moduleAddress = modules[registeredModuleIds[i]].moduleAddress;
            try IGameModule(moduleAddress).emergencyPause() {} catch {}
        }
        _pause();
    }
    
    /**
     * @notice 全モジュールの一時停止を解除
     */
    function unpauseAll() external onlyRole(ADMIN_ROLE) {
        for (uint256 i = 0; i < registeredModuleIds.length; i++) {
            address moduleAddress = modules[registeredModuleIds[i]].moduleAddress;
            try IGameModule(moduleAddress).emergencyUnpause() {} catch {}
        }
        _unpause();
    }
    
    // ============ AccessControl Overrides ============
    
    function supportsInterface(bytes4 interfaceId) public view override(AccessControl) returns (bool) {
        return super.supportsInterface(interfaceId);
    }
}
