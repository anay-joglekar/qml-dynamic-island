#!/usr/bin/env bash
# System stats for the QuickShell system panel.
# Outputs three lines:
#   hw:cpu_t|gpu_t|nvme_t|gpu_pct|vram_used|vram_total|cpu_freq
#   cpu:load_pct
#   disk:root_used_gb|root_total_gb|home_used_gb|home_total_gb

# ── Hardware temps + GPU ─────────────────────────────────────────────────────
sensors -j 2>/dev/null | python3 -c "
import json, sys
s = json.load(sys.stdin)
cpu_t  = round(s.get('k10temp-pci-00c3', {}).get('Tctl', {}).get('temp1_input', 0))
gpu_t  = round(s.get('amdgpu-pci-c500',  {}).get('edge', {}).get('temp1_input', 0))
nvme_t = round(s.get('nvme-pci-c100', {}).get('Composite', {}).get('temp1_input', 0))
try: gpu_pct = int(open('/sys/class/drm/card1/device/gpu_busy_percent').read())
except: gpu_pct = 0
try:
    vused = int(open('/sys/class/drm/card1/device/mem_info_vram_used').read())  // 1048576
    vtot  = int(open('/sys/class/drm/card1/device/mem_info_vram_total').read()) // 1048576
except: vused = vtot = 512
try:
    freqs = [float(l.split(':')[1]) for l in open('/proc/cpuinfo') if l.startswith('cpu MHz')]
    freq  = round(sum(freqs) / len(freqs) / 1000, 2) if freqs else 0.0
except: freq = 0.0
print(f'hw:{cpu_t}|{gpu_t}|{nvme_t}|{gpu_pct}|{vused}|{vtot}|{freq}')
"

# ── CPU usage (0.8 s sample) ─────────────────────────────────────────────────
python3 -c "
import time
def rs():
    v = list(map(int, open('/proc/stat').readline().split()[1:8]))
    return sum(v), v[3]
t1, i1 = rs()
time.sleep(0.8)
t2, i2 = rs()
dt = t2 - t1; di = i2 - i1
print('cpu:' + str(100 * (dt - di) // dt if dt else 0))
"

# ── Disk usage (GiB) ─────────────────────────────────────────────────────────
df --output=used,size / /home 2>/dev/null | awk '
  NR==2 { ru=$1/1048576; rt=$2/1048576 }
  NR==3 { hu=$1/1048576; ht=$2/1048576; printf "disk:%.1f|%.1f|%.1f|%.1f\n",ru,rt,hu,ht }
'
