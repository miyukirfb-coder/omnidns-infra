#!/usr/bin/env bash
set -e

INSTALL_DIR="$HOME/.infra"
BIN_PATH="/usr/local/bin/infra"

echo "[*] Initializing OMNIDNS INFRA installer..."

if command -v apt-get >/dev/null 2>&1; then
    echo "[*] Installing system dependencies (python3-venv, python3-pip)..."
    sudo apt-get update -qq
    sudo apt-get install -y -qq python3-venv python3-pip
fi

mkdir -p "$INSTALL_DIR"
cat << 'PYEOF' > "$INSTALL_DIR/infra.py"
import sys
import json
import socket
import urllib.request
from rich.console import Console
from rich.table import Table
from rich.panel import Panel

console = Console()

def resolve_ip(target):
    try:
        ip = socket.gethostbyname(target)
        return ip, None
    except socket.gaierror as e:
        return None, str(e)

def get_reverse_dns(ip):
    try:
        host, _, _ = socket.gethostbyaddr(ip)
        return host
    except Exception:
        return "None / Not Configured"

def fetch_ip_info(ip):
    fields = "status,message,country,regionName,city,isp,org,as,asname,hosting,proxy,mobile,query"
    url = f"http://ip-api.com/json/{ip}?fields={fields}"
    req = urllib.request.Request(url, headers={"User-Agent": "OMNIDNS-INFRA/1.0"})
    try:
        with urllib.request.urlopen(req, timeout=12) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            if data.get("status") != "success":
                return None, data.get("message", "Lookup failed")
            return data, None
    except Exception as e:
        return None, str(e)

def main():
    if len(sys.argv) < 2:
        console.print("[bold yellow]Usage:[/bold yellow] infra <domain_or_ip>")
        console.print("Example: infra google.com")
        sys.exit(1)

    target = sys.argv[1].strip()
    console.print(Panel(f"[bold cyan]OMNIDNS :: INFRASTRUCTURE MAPPING[/bold cyan]\nTarget: [bold]{target}[/bold]", expand=False))

    with console.status("[bold green]Resolving IP, Reverse DNS, and ASN telemetry...[/bold green]", spinner="dots"):
        ip, err = resolve_ip(target)
        if err:
            console.print(f"[red]DNS resolution failed:[/red] {err}")
            return

        ptr = get_reverse_dns(ip)
        info, api_err = fetch_ip_info(ip)

    if api_err:
        console.print(f"[red]Infrastructure lookup error:[/red] {api_err}")
        return

    table = Table(show_header=True, header_style="bold magenta", expand=True)
    table.add_column("Attribute", style="cyan", no_wrap=True)
    table.add_column("Value", style="white", overflow="fold")

    net_flags = []
    if info.get("hosting"):
        net_flags.append("Hosting / Cloud")
    if info.get("proxy"):
        net_flags.append("Proxy / VPN")
    if info.get("mobile"):
        net_flags.append("Mobile Network")
    flag_str = ", ".join(net_flags) if net_flags else "Standard / Unknown"

    location = f"{info.get('city', '-')}, {info.get('regionName', '-')}, {info.get('country', '-')}"

    table.add_row("IP Address", f"[bold green]{ip}[/bold green]")
    table.add_row("Reverse DNS (PTR)", ptr)
    table.add_row("ASN", info.get("as", "-"))
    table.add_row("AS Name", info.get("asname", "-"))
    table.add_row("Organization", info.get("org", "-"))
    table.add_row("ISP", info.get("isp", "-"))
    table.add_row("Location", location)
    table.add_row("Network Type", flag_str)

    console.print(table)

if __name__ == "__main__":
    main()
PYEOF

echo "[*] Setting up isolated Python environment..."
python3 -m venv "$INSTALL_DIR/venv"
"$INSTALL_DIR/venv/bin/pip" install --quiet --upgrade pip
"$INSTALL_DIR/venv/bin/pip" install --quiet rich

echo "[*] Registering global command 'infra'..."
sudo tee "$BIN_PATH" > /dev/null << BINEOF
#!/usr/bin/env bash
exec "$INSTALL_DIR/venv/bin/python" "$INSTALL_DIR/infra.py" "\$@"
BINEOF
sudo chmod +x "$BIN_PATH"

echo ""
echo "[+] OMNIDNS INFRA installed successfully!"
echo "    Run: infra google.com"
