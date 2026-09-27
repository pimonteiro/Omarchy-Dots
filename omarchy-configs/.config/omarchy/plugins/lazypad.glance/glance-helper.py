#!/usr/bin/env python3
import os
import sys
import json
import time
import ssl
import urllib.request
import urllib.error
import concurrent.futures

PLUGIN_DIR = os.path.dirname(os.path.abspath(__file__))
SITES_FILE = os.path.join(PLUGIN_DIR, "sites.json")
DEFAULT_GLANCE_CONFIG = "/home/lazypad/Documents/repos/Mimisbrunnr-k8s/glance-1/configmap.yaml"

SSL_CTX = ssl.create_default_context()
SSL_CTX.check_hostname = False
SSL_CTX.verify_mode = ssl.CERT_NONE

DEFAULT_ICON_MAP = {
    'immich': '󰄟',
    'actual-budget': '󰠘',
    'paperless': '󰈙',
    'paperless-ngx': '󰈙',
    'jellyfin': '󰕼',
    'jellyseerr': '󰿎',
    'seer': '󰿎',
    'hoarder': '󰋊',
    'planka': '󰨊',
    'bytestash': '󰆼',
    'warracker': '󰄲',
    'argocd': '󱃾',
    'argo-cd': '󱃾',
    'rancher': '󱃾',
    'pangolin': '󰖂',
    'authentik': '󰌾',
    'excalidraw': '󰽉',
    'contentshare': '󰢏',
    'it-tools': '󰋽',
    'sonarr': '󰑋',
    'radarr': '󰑋',
    'prowlarr': '󰑋',
    'bazarr': '󰑋',
    'profilarr': '󰑋',
    'qbittorrent': '󰇚',
    'jellystat': '󰄟',
    'router-pve': '󰒋',
    'proxmox': '󰒋',
    'odin': '󰒋',
    'thor': '󰒋',
    'pbs': '󰁯',
    'truenas': '󰋊',
    'truenas-scale': '󰋊',
    'opnsense': '󰒄',
    'portainer': '󰡨',
    'traefik': '󰒋',
    'uptime': '󰓅',
    'uptime-kuma': '󰓅',
    'grafana': '󰓅',
    'victoriametrics': '󰓅',
    'influxdb': '󰓅',
    'speedtest': '󰓅',
    'pulse': '󰓅',
    'nut': '󰚥',
    'scanopy': '󰄟'
}

def generate_default_sites():
    categories = []
    if os.path.exists(DEFAULT_GLANCE_CONFIG):
        try:
            with open(DEFAULT_GLANCE_CONFIG, 'r', errors='ignore') as f:
                lines = f.readlines()
            
            current_cat = None
            current_site = None
            in_sites = False

            for line in lines:
                stripped = line.strip()
                if stripped.startswith('title:') and not in_sites:
                    title_val = stripped.split('title:', 1)[1].strip().strip('\"\'')
                    current_cat = {'category': title_val, 'sites': []}
                    categories.append(current_cat)
                elif stripped == 'sites:':
                    in_sites = True
                elif in_sites and stripped.startswith('- title:'):
                    title_val = stripped.split('- title:', 1)[1].strip().strip('\"\'')
                    site_id = "".join([c if c.isalnum() else "-" for c in title_val.lower()]).strip("-")
                    current_site = {
                        'id': site_id,
                        'title': title_val,
                        'url': '',
                        'icon': '󰖟',
                        'enabled': True
                    }
                    if current_cat:
                        current_cat['sites'].append(current_site)
                elif in_sites and current_site and stripped.startswith('url:'):
                    current_site['url'] = stripped.split('url:', 1)[1].strip().strip('\"\'')
                elif in_sites and current_site and stripped.startswith('icon:'):
                    raw_icon = stripped.split('icon:', 1)[1].strip().replace('sh:', '').replace('.png', '').lower()
                    current_site['icon'] = DEFAULT_ICON_MAP.get(raw_icon, '󰖟')
                elif in_sites and (stripped.startswith('- type:') or stripped.startswith('widgets:')):
                    in_sites = False
                    current_site = None
            
            categories = [c for c in categories if len(c['sites']) > 0]
        except Exception:
            pass

    if not categories:
        categories = [
            {
                "category": "Personal",
                "sites": [
                    {"id": "immich", "title": "Immich", "url": "https://immich.pimonlab.xyz", "icon": "󰄟", "enabled": True},
                    {"id": "actual-budget", "title": "Actual Budget", "url": "https://actual-budget.pimonlab.xyz", "icon": "󰠘", "enabled": True},
                    {"id": "paperless", "title": "Paperless-NGX", "url": "https://paperless.pimonlab.xyz", "icon": "󰈙", "enabled": True},
                    {"id": "jellyfin", "title": "Jellyfin", "url": "https://jellyfin.pimonlab.xyz", "icon": "󰕼", "enabled": True},
                    {"id": "seerr", "title": "Seerr", "url": "https://seer.pimonlab.xyz", "icon": "󰿎", "enabled": True},
                    {"id": "hoarder", "title": "Hoarder", "url": "https://hoarder.pimonlab.xyz", "icon": "󰋊", "enabled": True}
                ]
            },
            {
                "category": "Infrastructure",
                "sites": [
                    {"id": "router-pve", "title": "Router PVE", "url": "https://router-pve.pimonlab.xyz", "icon": "󰒋", "enabled": True},
                    {"id": "odin", "title": "Odin", "url": "https://odin.pimonlab.xyz", "icon": "󰒋", "enabled": True},
                    {"id": "thor", "title": "Thor", "url": "https://thor.pimonlab.xyz", "icon": "󰒋", "enabled": True},
                    {"id": "truenas", "title": "TrueNas", "url": "https://truenas.pimonlab.xyz", "icon": "󰋊", "enabled": True},
                    {"id": "opnsense", "title": "OPNsense", "url": "https://opnsense.pimonlab.xyz", "icon": "󰒄", "enabled": True}
                ]
            },
            {
                "category": "Monitoring",
                "sites": [
                    {"id": "grafana", "title": "Grafana", "url": "https://grafana.pimonlab.xyz", "icon": "󰓅", "enabled": True},
                    {"id": "uptime", "title": "UptimeKuma", "url": "https://uptime.pimonlab.xyz", "icon": "󰓅", "enabled": True},
                    {"id": "argocd", "title": "ArgoCD", "url": "https://argocd.pimonlab.xyz", "icon": "󱃾", "enabled": True}
                ]
            }
        ]

    with open(SITES_FILE, 'w') as f:
        json.dump(categories, f, indent=2)
    return categories

def load_sites():
    if not os.path.exists(SITES_FILE):
        return generate_default_sites()
    try:
        with open(SITES_FILE, 'r') as f:
            return json.load(f)
    except Exception:
        return generate_default_sites()

def save_sites(categories):
    with open(SITES_FILE, 'w') as f:
        json.dump(categories, f, indent=2)

def check_site(site):
    url = site.get('url', '')
    if not url:
        return site['id'], False, 0, 0
    t0 = time.time()
    try:
        req = urllib.request.Request(
            url,
            headers={'User-Agent': 'Mozilla/5.0 (compatible; OmarchyGlance/1.0)'}
        )
        with urllib.request.urlopen(req, timeout=1.8, context=SSL_CTX) as resp:
            latency = int((time.time() - t0) * 1000)
            return site['id'], True, resp.status, latency
    except urllib.error.HTTPError as e:
        latency = int((time.time() - t0) * 1000)
        return site['id'], True, e.code, latency
    except Exception as e:
        latency = int((time.time() - t0) * 1000)
        return site['id'], False, 0, latency

def get_status(probe_all=False):
    categories = load_sites()
    
    # Collect sites to probe (all or only enabled)
    sites_to_probe = []
    for cat in categories:
        for s in cat.get('sites', []):
            if probe_all or s.get('enabled', True):
                sites_to_probe.append(s)

    site_status_map = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=20) as executor:
        results = list(executor.map(check_site, sites_to_probe))
    
    for s_id, online, code, lat in results:
        site_status_map[s_id] = {
            'online': online,
            'code': code,
            'latency': lat
        }

    total_online = 0
    total_enabled = 0
    
    enriched_categories = []
    for cat in categories:
        cat_sites = []
        for s in cat.get('sites', []):
            st = site_status_map.get(s['id'], {'online': False, 'code': 0, 'latency': 0})
            site_obj = {
                'id': s['id'],
                'title': s['title'],
                'url': s['url'],
                'icon': s.get('icon', '󰖟'),
                'enabled': s.get('enabled', True),
                'online': st['online'],
                'code': st['code'],
                'latency': st['latency']
            }
            if site_obj['enabled']:
                total_enabled += 1
                if site_obj['online']:
                    total_online += 1
            cat_sites.append(site_obj)
        enriched_categories.append({
            'category': cat['category'],
            'sites': cat_sites
        })

    return {
        'total_online': total_online,
        'total_enabled': total_enabled,
        'all_online': (total_online == total_enabled and total_enabled > 0),
        'categories': enriched_categories
    }

def toggle_site(site_id):
    categories = load_sites()
    toggled_to = True
    for cat in categories:
        for s in cat.get('sites', []):
            if s['id'] == site_id:
                s['enabled'] = not s.get('enabled', True)
                toggled_to = s['enabled']
                break
    save_sites(categories)
    return {'id': site_id, 'enabled': toggled_to}

def set_site_enabled(site_id, enabled):
    categories = load_sites()
    for cat in categories:
        for s in cat.get('sites', []):
            if s['id'] == site_id:
                s['enabled'] = enabled
                break
    save_sites(categories)
    return {'id': site_id, 'enabled': enabled}

def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "status"
    if cmd == "status":
        probe_all = (sys.argv[2] == "all") if len(sys.argv) > 2 else False
        print(json.dumps(get_status(probe_all)))
    elif cmd == "list":
        print(json.dumps(load_sites()))
    elif cmd == "toggle":
        site_id = sys.argv[2] if len(sys.argv) > 2 else ""
        print(json.dumps(toggle_site(site_id)))
    elif cmd == "set":
        site_id = sys.argv[2] if len(sys.argv) > 2 else ""
        enabled = (sys.argv[3].lower() in ['true', '1', 'yes']) if len(sys.argv) > 3 else True
        print(json.dumps(set_site_enabled(site_id, enabled)))
    else:
        print(json.dumps({"error": f"Unknown command {cmd}"}))

if __name__ == "__main__":
    main()
