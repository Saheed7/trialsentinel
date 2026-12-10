"""Static guards on the AWS configuration: the properties ADR 0007 depends on."""

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "infra" / "app"


def _tf() -> str:
    return "\n".join(p.read_text(encoding="utf-8") for p in sorted(APP.glob("*.tf")))


def test_security_group_admits_no_inbound_traffic() -> None:
    assert "ingress" not in _tf()


def test_instance_requires_imdsv2_with_room_for_containers() -> None:
    tf = _tf()
    assert 'http_tokens                 = "required"' in tf
    assert "http_put_response_hop_limit = 2" in tf


def test_no_secret_values_in_terraform_or_boot_script() -> None:
    text = _tf() + (APP / "user_data.sh.tftpl").read_text(encoding="utf-8")
    assert not re.search(r"(?i)(password|secret|api_key)\s*=\s*\"[^\"$]", text)
    assert "$(param pg_password)" in text and "$(param api_keys_sha256)" in text


def test_teardown_removes_images_and_data() -> None:
    tf = _tf()
    assert "force_delete         = true" in tf and "force_destroy = true" in tf


def test_storage_is_private_and_encrypted() -> None:
    tf = _tf()
    for setting in ("block_public_acls", "block_public_policy", "restrict_public_buckets"):
        assert f"{setting}" in tf
    assert "encrypted             = true" in tf


def test_iam_documents_are_valid_json_and_scoped() -> None:
    policy = json.loads((ROOT / "infra" / "iam" / "deployer-policy.json").read_text())
    for statement in policy["Statement"]:
        if statement["Action"] == "ec2:*":
            assert statement["Condition"]["StringEquals"]["aws:RequestedRegion"] == "us-east-1"
        if statement["Sid"] == "InstanceRoleOnly":
            assert all("trialsentinel-" in r for r in statement["Resource"])
