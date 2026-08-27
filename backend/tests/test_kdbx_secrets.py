"""KeePass secrets path: data root default, env override, legacy migrate."""

from __future__ import annotations

from pathlib import Path

import pytest

from homesync_server.kdbx import secrets as kdbx_secrets


def test_secrets_path_defaults_under_data_root(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.delenv("HOMESYNC_KDBX_SECRETS", raising=False)
    monkeypatch.setenv("HOMESYNC_DATA", str(tmp_path / "store"))
    monkeypatch.setenv("HOMESYNC_CONFIG", str(tmp_path / "cfg" / "config.toml"))
    assert kdbx_secrets.secrets_path() == (tmp_path / "store" / "kdbx_secrets.json").resolve()


def test_secrets_path_env_override(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv("HOMESYNC_DATA", str(tmp_path / "store"))
    override = tmp_path / "elsewhere" / "vault.json"
    monkeypatch.setenv("HOMESYNC_KDBX_SECRETS", str(override))
    assert kdbx_secrets.secrets_path() == override.resolve()


def test_legacy_secrets_migrated_on_read(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    store = tmp_path / "store"
    cfg_dir = tmp_path / "cfg"
    cfg_dir.mkdir()
    legacy = cfg_dir / "kdbx_secrets.json"
    legacy.write_text('{"fid-1": "hunter2"}\n', encoding="utf-8")
    legacy.chmod(0o600)

    monkeypatch.delenv("HOMESYNC_KDBX_SECRETS", raising=False)
    monkeypatch.setenv("HOMESYNC_DATA", str(store))
    monkeypatch.setenv("HOMESYNC_CONFIG", str(cfg_dir / "config.toml"))

    assert kdbx_secrets.get_password("fid-1") == "hunter2"
    dest = store / "kdbx_secrets.json"
    assert dest.is_file()
    assert dest.stat().st_mode & 0o777 == 0o600
    assert '"fid-1"' in dest.read_text(encoding="utf-8")
    # Legacy file left in place (operator may remove after verifying).
    assert legacy.is_file()


def test_set_password_writes_under_data_root(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    store = tmp_path / "store"
    monkeypatch.delenv("HOMESYNC_KDBX_SECRETS", raising=False)
    monkeypatch.setenv("HOMESYNC_DATA", str(store))
    monkeypatch.setenv("HOMESYNC_CONFIG", str(tmp_path / "cfg" / "config.toml"))

    written = kdbx_secrets.set_password("fid-2", "secret")
    assert written == (store / "kdbx_secrets.json").resolve()
    assert written.stat().st_mode & 0o777 == 0o600
    assert kdbx_secrets.get_password("fid-2") == "secret"


def test_env_override_skips_legacy_migrate(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    store = tmp_path / "store"
    cfg_dir = tmp_path / "cfg"
    cfg_dir.mkdir()
    (cfg_dir / "kdbx_secrets.json").write_text('{"legacy": "pw"}\n', encoding="utf-8")
    override = tmp_path / "override.json"

    monkeypatch.setenv("HOMESYNC_DATA", str(store))
    monkeypatch.setenv("HOMESYNC_CONFIG", str(cfg_dir / "config.toml"))
    monkeypatch.setenv("HOMESYNC_KDBX_SECRETS", str(override))

    assert kdbx_secrets.get_password("legacy") is None
    assert not (store / "kdbx_secrets.json").exists()
    assert not override.exists()
