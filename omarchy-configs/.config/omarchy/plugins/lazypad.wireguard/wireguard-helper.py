#!/usr/bin/env python3
import os
import sys
import glob
import json
import subprocess

def find_configs():
    search_dirs = [
        os.path.expanduser("~/Documents"),
        os.path.expanduser("~/.config/wireguard"),
        "/etc/wireguard"
    ]
    configs = []
    seen = set()
    for d in search_dirs:
        if os.path.isdir(d):
            for f in sorted(glob.glob(os.path.join(d, "*.conf"))):
                base = os.path.basename(f)
                name = os.path.splitext(base)[0]
                if name in seen:
                    continue
                seen.add(name)
                
                cfg = {
                    "name": name,
                    "path": os.path.abspath(f),
                    "endpoint": "",
                    "address": "",
                    "dns": ""
                }
                try:
                    with open(f, "r", errors="ignore") as cf:
                        for line in cf:
                            line = line.strip()
                            if line.startswith("Address"):
                                cfg["address"] = line.split("=", 1)[1].strip()
                            elif line.startswith("Endpoint"):
                                cfg["endpoint"] = line.split("=", 1)[1].strip()
                            elif line.startswith("DNS"):
                                cfg["dns"] = line.split("=", 1)[1].strip()
                except Exception:
                    pass
                configs.append(cfg)
    return configs

def get_active_interfaces():
    active = []
    for iface in glob.glob("/sys/class/net/wg*"):
        name = os.path.basename(iface)
        rx = 0
        tx = 0
        try:
            with open(f"{iface}/statistics/rx_bytes") as f:
                rx = int(f.read().strip())
            with open(f"{iface}/statistics/tx_bytes") as f:
                tx = int(f.read().strip())
        except Exception:
            pass
        
        ip_addr = ""
        try:
            ip_out = subprocess.check_output(["ip", "-j", "addr", "show", name], text=True, stderr=subprocess.DEVNULL)
            ip_data = json.loads(ip_out)
            if ip_data and len(ip_data) > 0:
                addrs = ip_data[0].get("addr_info", [])
                if addrs:
                    ip_addr = f"{addrs[0].get('local', '')}/{addrs[0].get('prefixlen', '')}"
        except Exception:
            pass

        active.append({
            "name": name,
            "ip_address": ip_addr,
            "rx_bytes": rx,
            "tx_bytes": tx
        })
    return active

def get_status():
    configs = find_configs()
    active_ifaces = get_active_interfaces()
    connected = len(active_ifaces) > 0
    active_iface = active_ifaces[0] if connected else None

    active_name = active_iface["name"] if active_iface else (configs[0]["name"] if configs else "wg0")
    
    # Find matching config
    matched_cfg = None
    for c in configs:
        if c["name"] == active_name:
            matched_cfg = c
            break
    if not matched_cfg and configs:
        matched_cfg = configs[0]

    ip_address = ""
    endpoint = ""
    dns = ""
    if active_iface and active_iface["ip_address"]:
        ip_address = active_iface["ip_address"]
    elif matched_cfg:
        ip_address = matched_cfg["address"]

    if matched_cfg:
        endpoint = matched_cfg["endpoint"]
        dns = matched_cfg["dns"]

    return {
        "connected": connected,
        "interface": active_iface["name"] if active_iface else "",
        "active_config": active_name,
        "ip_address": ip_address,
        "endpoint": endpoint,
        "dns": dns,
        "rx_bytes": active_iface["rx_bytes"] if active_iface else 0,
        "tx_bytes": active_iface["tx_bytes"] if active_iface else 0,
        "configs": configs
    }

def run_wg_quick(action, config_name=None):
    configs = find_configs()
    target_config = None
    if config_name:
        for c in configs:
            if c["name"] == config_name or c["path"] == config_name:
                target_config = c
                break
        if not target_config and os.path.isfile(config_name):
            target_config = {"name": os.path.splitext(os.path.basename(config_name))[0], "path": os.path.abspath(config_name)}
    if not target_config and configs:
        target_config = configs[0]

    if not target_config:
        default_path = os.path.expanduser("~/Documents/wg0.conf")
        target_config = {"name": "wg0", "path": default_path}

    conf_path = target_config["path"]
    conf_name = target_config["name"]

    cmd = ["wg-quick", action, conf_path]
    res = subprocess.run(["sudo", "-n"] + cmd, capture_output=True, text=True)
    if res.returncode != 0:
        res = subprocess.run(["pkexec"] + cmd, capture_output=True, text=True)
    
    success = (res.returncode == 0)
    err = res.stderr.strip() or res.stdout.strip()
    
    if success:
        if action == "up":
            subprocess.run(["notify-send", "WireGuard", f"VPN Connected ({conf_name})", "-i", "network-vpn", "-a", "WireGuard"], check=False)
        else:
            subprocess.run(["notify-send", "WireGuard", f"VPN Disconnected ({conf_name})", "-i", "network-vpn", "-a", "WireGuard"], check=False)
    else:
        if err:
            subprocess.run(["notify-send", "WireGuard", f"Action failed: {err}", "-i", "dialog-error", "-a", "WireGuard"], check=False)

    return {"success": success, "error": err, "action": action, "config": conf_name}

def toggle_vpn(config_name=None):
    status = get_status()
    if status["connected"]:
        target = status["interface"] or config_name
        return run_wg_quick("down", target)
    else:
        target = config_name or status["active_config"]
        return run_wg_quick("up", target)

def main():
    action = sys.argv[1] if len(sys.argv) > 1 else "status"
    target = sys.argv[2] if len(sys.argv) > 2 else None

    if action == "status":
        print(json.dumps(get_status()))
    elif action == "up":
        print(json.dumps(run_wg_quick("up", target)))
    elif action == "down":
        print(json.dumps(run_wg_quick("down", target)))
    elif action == "toggle":
        print(json.dumps(toggle_vpn(target)))
    else:
        print(json.dumps({"error": f"Unknown action: {action}"}))

if __name__ == "__main__":
    main()
