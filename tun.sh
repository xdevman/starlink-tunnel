#!/bin/bash

# --- CONFIGURATION ---
IRAN_VPS_IP="X.X.X.X"
FOREIGN_VPS_IP="X.X.X.X"
EXT_IF="wlp2s0" iran interface
INT_IF="enp3s0" starlink interface

# --- BINARY PATHS ---
BACKHAUL_EXEC="/home/username/Desktop/backhaul"
BACKHAUL_CONF="/home/username/Desktop/config.toml"
XRAY_EXEC="/home/username/Desktop/xray"
XRAY_CONF="/home/username/Desktop/bridge.json"

cleanup() {
    echo "Stopping services..."
    pkill -x backhaul
    pkill -x xray
    exit 0
}
trap cleanup SIGTERM SIGINT

# --- NETWORK TUNING ---
sysctl -w net.ipv4.ip_forward=1 >/dev/null
sysctl -w net.ipv4.conf.all.rp_filter=0 >/dev/null

echo "Multi-Hop Monitor Started."

while true; do
    # 1. RE-DETECT GATEWAYS (Important for reconnects)
    MOBINET_GW=$(ip route show dev $EXT_IF | grep default | awk '{print $3}')
    STARLINK_GW=$(ip route show dev $INT_IF | grep default | awk '{print $3}')

    # 2. ROUTING ENFORCEMENT
    if [ -n "$STARLINK_GW" ]; then
        if ! ip route show | grep -q "$FOREIGN_VPS_IP via $STARLINK_GW"; then
            echo "$(date): Starlink Connected. Routing..."
            ip route replace $FOREIGN_VPS_IP via $STARLINK_GW dev $INT_IF
        fi
    fi

    if [ -n "$MOBINET_GW" ]; then
        if ! ip route show | grep -q "$IRAN_VPS_IP via $MOBINET_GW"; then
            ip route replace $IRAN_VPS_IP via $MOBINET_GW dev $EXT_IF
        fi
    fi

    # 3. BACKHAUL WATCHDOG
    if [ -n "$STARLINK_GW" ]; then
        if ! pgrep -x "backhaul" > /dev/null; then
            $BACKHAUL_EXEC -c $BACKHAUL_CONF > /dev/null 2>&1 &
        fi
    fi

    # 4. XRAY WATCHDOG
    if ! pgrep -x "xray" > /dev/null; then
        $XRAY_EXEC run -c $XRAY_CONF > /dev/null 2>&1 &
    fi

    sleep 15
done
