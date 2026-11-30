#!/usr/bin/env python3
import argparse
import json
import ipaddress
import re
import shutil
from pathlib import Path


def patch_network_security(decompiled: Path, ca_file: Path) -> None:
    res_raw = decompiled / "res" / "raw"
    res_xml = decompiled / "res" / "xml"
    res_raw.mkdir(parents=True, exist_ok=True)
    res_xml.mkdir(parents=True, exist_ok=True)

    shutil.copy2(ca_file, res_raw / "dtunnel_ca.pem")
    nsc = res_xml / "network_security_config.xml"
    nsc.write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        "<network-security-config>\n"
        '    <base-config cleartextTrafficPermitted="true">\n'
        "        <trust-anchors>\n"
        '            <certificates src="system" />\n'
        '            <certificates src="@raw/dtunnel_ca" />\n'
        "        </trust-anchors>\n"
        "    </base-config>\n"
        "</network-security-config>\n",
        encoding="utf-8",
    )


def patch_assets(decompiled: Path, host: str, port: int, ca_file: Path, reply_key_file: Path) -> None:
    assets_dir = decompiled / "assets"
    assets_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy2(ca_file, assets_dir / "ca.pem")
    shutil.copy2(reply_key_file, assets_dir / "server_reply_key.json")

    endpoint_cfg = {
        "host": host,
        "port": int(port),
        "tls": True,
    }
    (assets_dir / "dtunnel_server.json").write_text(
        json.dumps(endpoint_cfg, indent=2) + "\n",
        encoding="utf-8",
    )


def patch_smali_endpoints(decompiled: Path, host: str, port: int, reply_key_data: dict) -> int:
    if not 1 <= port <= 65535:
        raise ValueError("A porta gRPC deve estar entre 1 e 65535.")
    try:
        ipaddress.ip_address(host)
    except ValueError:
        if len(host) > 253 or not all(re.fullmatch(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?", label, re.I)
                                      for label in host.split(".")):
            raise ValueError("Host gRPC inválido.")

    # Só altere literais usados diretamente para abrir o canal gRPC.
    literal_host = (r'(?P<hop>const-string(?:/jumbo)?)\s+(?P<hr>[vp]\d+),\s*'
                    r'"(?:grpc\.dtunnel|api\.dtunnel|dtunnel\.app)[a-zA-Z0-9.-]*"')
    literal_port = r'const(?:/4|/16)?\s+(?P<pr>[vp]\d+),\s*(?:0x[0-9a-fA-F]+|\d+)'
    gap = r'[ \t]*(?:#[^\n]*)?\n(?:[ \t]*(?:\.line \d+|#[^\n]*)?[ \t]*\n)*[ \t]*'
    call = (r'invoke-static\s+\{(?P=hr),\s*(?P=pr)\},\s*'
            r'Lio/grpc/[\w/$]+;->forAddress\(Ljava/lang/String;I\)L[\w/$]+;')
    patterns = [(re.compile(r'(?m)^([ \t]*)' + first + gap + second + gap + '(?=' + call + ')'), reverse)
                for first, second, reverse in [(literal_host, literal_port, False),
                                               (literal_port, literal_host, True)]]
    matches = 0
    pending = []
    for directory in sorted(decompiled.glob("smali*")):
        for file in directory.rglob("*.smali"):
            original = file.read_text(encoding="utf-8")
            updated = original
            for pattern, reverse in patterns:
                def replace(match):
                    if match['hr'] == match['pr']:
                        raise ValueError("Registradores de endereço ambíguos.")
                    indent = match[1]
                    instructions = [f'{match["hop"]} {match["hr"]}, "{host}"',
                                    f'const {match["pr"]}, {hex(port)}']
                    if reverse:
                        instructions.reverse()
                    return indent + ("\n" + indent).join(instructions) + "\n" + indent
                updated, count = pattern.subn(replace, updated)
                matches += count
            spki = reply_key_data.get("spki_base64", "")
            if spki:
                updated = re.sub(r"MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE[A-Za-z0-9+/=]+",
                                 lambda _: spki, updated)
            if updated != original:
                pending.append((file, updated))
    if not matches:
        raise ValueError("APK incompatível: não foi identificado um canal gRPC com host e porta verificáveis.")
    for file, updated in pending:
        file.write_text(updated, encoding="utf-8")
    return matches


def main() -> None:
    parser = argparse.ArgumentParser(description="Aplica patch de endpoint e certificados no DTunnel APK")
    parser.add_argument("--decompiled", required=True, type=Path)
    parser.add_argument("--host", required=True)
    parser.add_argument("--port", required=True, type=int)
    parser.add_argument("--ca", required=True, type=Path)
    parser.add_argument("--reply-key", required=True, type=Path)
    args = parser.parse_args()

    reply_data = json.loads(args.reply_key.read_text(encoding="utf-8"))
    count = patch_smali_endpoints(args.decompiled, args.host, args.port, reply_data)
    patch_network_security(args.decompiled, args.ca)
    patch_assets(args.decompiled, args.host, args.port, args.ca, args.reply_key)
    print(f"[patch_apk] Concluído. Chamadas gRPC configuradas: {count}")


if __name__ == "__main__":
    main()
