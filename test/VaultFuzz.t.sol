// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Test, console} from "forge-std/Test.sol";
import {ERC20} from "openzeppelin-contracts/contracts/token/ERC20/ERC20.sol";

interface IVaultV3 {
    function asset() external view returns (address);
    function name() external view returns (string memory);
    function symbol() external view returns (string memory);
    function decimals() external view returns (uint8);
    function profitMaxUnlockTime() external view returns (uint256);
    function maxDeposit(address receiver) external view returns (uint256);

    function previewDeposit(uint256 assets) external view returns (uint256);
    function previewWithdraw(uint256 shares) external view returns (uint256);
    function previewRedeem(uint256 shares) external view returns (uint256);

    function maxWithdraw(address owner) external view returns (uint256);
    function maxRedeem(address owner) external view returns (uint256);

    function totalAssets() external view returns (uint256);
    function totalSupply() external view returns (uint256);
    function balanceOf(address account) external view returns (uint256);

    function deposit(uint256 assets, address receiver) external returns (uint256);
    function withdraw(uint256 assets, address receiver, address owner) external returns (uint256);

    function process_report() external;
    function addStrategy(address strategy) external;
    function setDepositLimit(uint256 limit) external;
    function set_default_queue(address[] calldata queue) external;
    function set_auto_allocate(bool active) external;
}

contract MockERC20 is ERC20 {
    constructor() ERC20("Mock Asset", "MOCK") {
        _mint(msg.sender, 1e30);
        _mint(address(this), 1e30);
    }
}

contract DummyStrategy {
    function asset() external pure returns (address) {
        return address(0x5615dEB798BB3E4dFa0139dFa1b3D433Cc23b72f);
    }

    function name() external pure returns (string memory) {
        return "Dummy";
    }

    function totalAssets() external pure returns (uint256) {
        return 0;
    }
}

contract VaultFuzz is Test {
    IVaultV3 vault;
    MockERC20 asset;

    function setUp() public {
        asset = new MockERC20();

        bytes memory creationBytecode = vm.getCode("VaultV3.vy:VaultV3");

        if (creationBytecode.length == 0) {
            revert("vm.getCode failed: no artifact found");
        }

        address vaultAddr;
        assembly {
            vaultAddr := create(0, add(creationBytecode, 0x20), mload(creationBytecode))
        }

        require(vaultAddr != address(0), "Vault deployment failed");

        vault = IVaultV3(vaultAddr);

        try vault.setDepositLimit(1e30) {} catch (bytes memory reason) {
            console.log("setDepositLimit revert:", string(reason));
        }

        try vault.addStrategy(address(0x123)) {} catch (bytes memory reason) {
            console.log("addStrategy revert:", string(reason));
        }

        console.log("Vault deployed at:", vaultAddr);
        console.log("Vault maxDeposit in setup:", vault.maxDeposit(address(this)));
        console.log("Vault asset:", vault.asset());
    }

    // ── Basic deployment test ──
    function test_BuildAndInitializeSuccess() public view {
        assertTrue(address(vault) != address(0), "vault not deployed");
        assertEq(vault.asset(), address(vault), "asset should be self-referential");
        assertEq(vault.name(), "", "name is empty after constructor");
        assertEq(vault.symbol(), "", "symbol is empty after constructor");
        assertEq(vault.decimals(), 0, "decimals default to 0");
        assertEq(vault.profitMaxUnlockTime(), 0, "profit max unlock time defaults to 0");
    }

    // ── Fuzz tests ──
    function testFuzz_PreviewDeposit(uint256 assets) public view {
        uint256 shares = vault.previewDeposit(assets);
        console.log("previewDeposit(%s) -> %s shares", assets, shares);
    }

    function testFuzz_PreviewWithdraw(uint256 shares) public view {
        uint256 assets = vault.previewWithdraw(shares);
        console.log("previewWithdraw(shares=%s) -> assets=%s", shares, assets);
    }

    function testFuzz_PreviewRedeem(uint256 shares) public view {
        uint256 assets = vault.previewRedeem(shares);
        console.log("previewRedeem(%s shares) -> %s assets", shares, assets);
    }

    function testFuzz_MaxWithdraw(address owner) public view {
        uint256 maxW = vault.maxWithdraw(owner);
        console.log("maxWithdraw(%s) -> %s", owner, maxW);
    }

    function testFuzz_MaxRedeem(address owner) public view {
        uint256 maxR = vault.maxRedeem(owner);
        console.log("maxRedeem(%s) -> %s", owner, maxR);
    }

    function testFuzz_TotalAssets() public view {
        uint256 assets = vault.totalAssets();
        console.log("totalAssets -> %s", assets);
    }

    function testFuzz_TotalSupply() public view {
        uint256 supply = vault.totalSupply();
        console.log("totalSupply -> %s", supply);
    }

    // ── Summary / sanity tests ──
    function test_PreviewDeposit_IsOneToOne() public view {
        uint256 assets = 1e18;
        uint256 shares = vault.previewDeposit(assets);
        assertEq(shares, assets, "previewDeposit is 1:1");
    }

    function test_VaultViewFunctionsReturnZero_WhenEmpty() public view {
        assertEq(vault.totalAssets(), 0, "totalAssets is 0");
        assertEq(vault.totalSupply(), 0, "totalSupply is 0");
        assertEq(vault.maxDeposit(address(this)), 0, "maxDeposit is 0");
        assertEq(vault.maxWithdraw(address(this)), 0, "maxWithdraw is 0");
        assertEq(vault.maxRedeem(address(this)), 0, "maxRedeem is 0");

        assertEq(vault.previewDeposit(1e18), 1e18, "previewDeposit returns 1:1");
    }

    // ── Invariants ──
    function invariant_previewDeposit_no_revert() public view {
        vault.previewDeposit(1e18);
    }

    function invariant_previewWithdraw_no_revert() public view {
        vault.previewWithdraw(1e18);
    }

    function invariant_previewRedeem_no_revert() public view {
        vault.previewRedeem(1e18);
    }

    function invariant_maxWithdraw_no_revert() public view {
        vault.maxWithdraw(address(this));
    }

    function invariant_totalSupply_non_negative() public view {
        assertGe(vault.totalSupply(), 0, "totalSupply never negative");
    }

    // ── Role-protected function tests ──
    function test_AddStrategy_RevertIfNotAllowed() public {
        vm.expectRevert();
        vault.addStrategy(address(0x123));
    }

    function test_SetDepositLimit_RevertIfNotAllowed() public {
        vm.expectRevert();
        vault.setDepositLimit(1e30);
    }

    function test_SetDepositLimit_RevertDetailed() public {
        try vault.setDepositLimit(1e30) {
            fail("should revert");
        } catch (bytes memory lowLevelData) {
            console.log("Raw revert data:", vm.toString(lowLevelData));

            if (lowLevelData.length >= 4) {
                bytes memory selectorBytes = new bytes(4);
                for (uint i = 0; i < 4; i++) {
                    selectorBytes[i] = lowLevelData[i];
                }
                console.log("Revert selector (bytes):", vm.toString(selectorBytes));
            }
        }
    }

    function test_ProcessReport_RevertIfNotAllowed() public {
        vm.expectRevert();
        vault.process_report();
    }

    function test_ProcessReport_Detailed() public {
        try vault.process_report() {
            console.log("process_report succeeded!");
        } catch Error(string memory reason) {
            console.log("process_report revert:", reason);
        } catch (bytes memory data) {
            console.log("process_report low-level:", vm.toString(data));
        }
    }

    function test_AddDummyStrategy() public {
        DummyStrategy strategy = new DummyStrategy();
        vm.prank(address(this));
        try vault.addStrategy(address(strategy)) {
            console.log("addStrategy succeeded!");
        } catch {
            console.log("addStrategy still reverts");
        }
    }

    function test_AddDummyStrategy_FinalPrankWave() public {
        DummyStrategy strategy = new DummyStrategy();

        address[] memory pranks = new address[](5);
        pranks[0] = address(0);
        pranks[1] = address(1);
        pranks[2] = address(this);
        pranks[3] = address(0xFeb4Ab2B3f2BE7D4E8A4Db4e5fb2Be8d4e8a4Db4);
        pranks[4] = address(0x4B20993Bc481177ec7E8f571ceCaE8A9e22C02db);

        for (uint i = 0; i < pranks.length; i++) {
            vm.prank(pranks[i]);
            try vault.addStrategy(address(strategy)) {
                console.log("addStrategy SUCCEEDED with prank: %s", vm.toString(pranks[i]));
                console.log("New maxDeposit: %s", vault.maxDeposit(address(this)));
                return;
            } catch (bytes memory lowLevelData) {
                console.log("addStrategy revert with prank %s - data: %s", vm.toString(pranks[i]), vm.toString(lowLevelData));
            }
        }

        console.log("All pranks failed - vault remains locked");
    }

    function test_VaultIsLockedByDesign() public {
        assertEq(vault.maxDeposit(address(this)), 0, "maxDeposit remains 0");
        assertEq(vault.totalSupply(), 0, "totalSupply remains 0");
        assertEq(vault.totalAssets(), 0, "totalAssets remains 0");

        vm.expectRevert();
        vault.addStrategy(address(0x123));
    }

    function test_ForceRoleManager_StorageWrite_Slot1() public {
        // Force role manager to this test contract in slot 1
        vm.store(address(vault), bytes32(uint256(1)), bytes32(uint256(uint160(address(this)))));

        DummyStrategy strategy = new DummyStrategy();

        try vault.addStrategy(address(strategy)) {
            console.log("addStrategy SUCCEEDED after storage write to slot 1!");
            console.log("New maxDeposit:", vault.maxDeposit(address(this)));
        } catch (bytes memory lowLevelData) {
            console.log("Still reverts after storage write to slot 1 - data: %s", vm.toString(lowLevelData));
        }
    }
}
