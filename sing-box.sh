#!/bin/bash

declare -g SERVER_AWG_IF_CONF_ROOT_DIR="/etc/amnezia/amneziawg"
declare -g SERVER_PUBLIC_IP="$(curl -s https://cloudflare.com/cdn-cgi/trace | grep ip | awk -F '=' '{ print $2 }')"

function distribution() {
    if [ ! -f "/etc/debian_version" ]; then
        echo "ERROR: Linux distribution must be Ubuntu!"
        exit 1
    fi
}

function root() {
    if [ "$(echo ${USER})" != "root" ]; then
        echo "WARNING: You must be root to run the script!"
        exit 1
    fi
}

function install() {
    local HOSTNAME="$(hostname)"

    if [ -f "/usr/bin/sing-box" ]; then
        echo "NOTICE: The sing-box binary file is installed, no need to reinstall!"
    else
        if [ "${HOSTNAME}" == "pikvm" ] || \
           [ "${HOSTNAME}" == "cmcc" ] || \
           [ "${HOSTNAME}" == "verizon" ] || \
           [ "${HOSTNAME}" == "at&t" ] || \
           [ "${HOSTNAME}" == "t-mobile" ] || \
           [ "${HOSTNAME}" == "aws" ] || \
           [ "${HOSTNAME}" == "us-west-1a" ] || \
           [ "${HOSTNAME}" == "us-west-2a" ] || \
           [ "${HOSTNAME}" == "us-west-2-wl1-sfo-wlz-1" ] || \
           [ "${HOSTNAME}" == "ap-east-1a" ] || \
           [ "${HOSTNAME}" == "azure" ] || \
           [ "${HOSTNAME}" == "gcp" ]; then
            curl -fsSL https://sing-box.app/install.sh | sh -s -- --version 1.15.0-alpha.15 >/dev/null 2>&1
        else
            echo "WARNING: The hostname must be one of the following:"
            echo "  - pikvm"
            echo "  - cmcc"
            echo "  - verizon"
            echo "  - at&t"
            echo "  - t-mobile"
            echo "  - aws"
            echo "  - us-west-1a"
            echo "  - us-west-2a"
            echo "  - us-west-2-wl1-sfo-wlz-1"
            echo "  - ap-east-1a"
            echo "  - azure"
            echo "  - gcp"
            exit 1
        fi

        if [ -d "/etc/sing-box" ]; then
            rm /etc/sing-box/config.json.dpkg-new >/dev/null 2>&1
        fi
    fi
    exit 0
}

function generate_amneziawg() {
    if [ ! -f "/usr/bin/sing-box" ]; then
        echo "WARNING: The sing-box binary file isn't installed!"
        exit 1
    fi

    if [ ! -f "${SERVER_AWG_IF_CONF_ROOT_DIR}/awg0.conf" ]; then
        echo "ERROR: No such a file!"
        echo "  - ${SERVER_AWG_IF_CONF_ROOT_DIR}/awg0.conf"
        exit 1
    fi

    if [ ! -d "/etc/sing-box" ]; then
        mkdir /etc/sing-box
    fi

    if [[ "${SERVER_PUBLIC_IP}" == *":"* ]]; then
        wget -q https://raw.githubusercontent.com/sengshinlee/awg2sing-tun2socks5/refs/heads/main/templates/amneziawg/server/ubuntu/sing-tun2socks5/config.ipv4.obfs.json5 -P /etc/sing-box
        wget -q https://raw.githubusercontent.com/sengshinlee/awg2sing-tun2socks5/refs/heads/main/templates/amneziawg/server/ubuntu/sing-tun2socks5/config.obfs.json5 -P /etc/sing-box

        sed '31i PreUp = ip -4 rule add iif awg0 lookup 2022 priority 8990 >/dev/null 2>&1 || true\
PreUp = ip -6 rule add iif awg0 lookup 2022 priority 8990 >/dev/null 2>&1 || true\
PreUp = sing-box run -c /etc/sing-box/config.obfs.json5 & >/dev/null 2>&1' ${SERVER_AWG_IF_CONF_ROOT_DIR}/awg0.conf | \
        tee ${SERVER_AWG_IF_CONF_ROOT_DIR}/awg0.sing-box.conf >/dev/null 2>&1

        sed -i '54i PostDown = ip -4 rule del iif awg0 lookup 2022 priority 8990 >/dev/null 2>&1 || true\
PostDown = ip -6 rule del iif awg0 lookup 2022 priority 8990 >/dev/null 2>&1 || true\
PostDown = pkill -15 -f "sing-box run -c /etc/sing-box/config.obfs.json5"' ${SERVER_AWG_IF_CONF_ROOT_DIR}/awg0.sing-box.conf >/dev/null 2>&1

        echo "WARNING:"
        echo ""
        echo -e "  When you use \"config.ipv4.obfs.json5\", you must rename it to \"config.obfs.json5\"."
        echo ""
    else
        wget -q https://raw.githubusercontent.com/sengshinlee/awg2sing-tun2socks5/refs/heads/main/templates/amneziawg/server/ubuntu/sing-tun2socks5/config.ipv4.obfs.json5 -O /etc/sing-box/config.obfs.json5

        sed '33i PreUp = ip -4 rule add iif awg0 lookup 2022 priority 8990 >/dev/null 2>&1 || true\
PreUp = sing-box run -c /etc/sing-box/config.obfs.json5 & >/dev/null 2>&1' ${SERVER_AWG_IF_CONF_ROOT_DIR}/awg0.conf | \
        tee ${SERVER_AWG_IF_CONF_ROOT_DIR}/awg0.sing-box.conf >/dev/null 2>&1

        sed -i '45i PostDown = ip -4 rule del iif awg0 lookup 2022 priority 8990 >/dev/null 2>&1 || true\
PostDown = pkill -15 -f "sing-box run -c /etc/sing-box/config.obfs.json5"' ${SERVER_AWG_IF_CONF_ROOT_DIR}/awg0.sing-box.conf >/dev/null 2>&1
    fi

    sed -i 's/\bawg0\b/awg0.sing-box/g' ${SERVER_AWG_IF_CONF_ROOT_DIR}/awg0.sing-box.conf >/dev/null 2>&1
    exit 0
}

function remove() {
    if [ -f "/usr/bin/sing-box" ]; then
        rm /usr/local/bin/awg-quick-cron.sh >/dev/null 2>&1
        rm /var/log/awg-quick-cron.log >/dev/null 2>&1
        rm /usr/local/bin/sing-box-run-cron.sh >/dev/null 2>&1
        rm /var/log/sing-box-run-cron.log >/dev/null 2>&1

        awg-quick down awg0.sing-box >/dev/null 2>&1
        pkill -15 -f "sing-box run -c /etc/sing-box/config.obfs.json5" >/dev/null 2>&1
        apt-get purge sing-box -y >/dev/null 2>&1

        if [ -d "/etc/sing-box" ]; then
            rm -rf /etc/sing-box >/dev/null 2>&1
            rm ${SERVER_AWG_IF_CONF_ROOT_DIR}/awg0.sing-box.conf >/dev/null 2>&1
        fi

        apt-get autoremove --purge -y >/dev/null 2>&1

        echo "NOTICE:"
        echo "  - Remove your cron schedule?"
        echo ""
        echo "      crontab -e"
        echo ""
    else
        echo "NOTICE: Not installed, no need to remove!"
    fi
    exit 0
}

function awg_quick_cron() {
    cat >/usr/local/bin/awg-quick-cron.sh <<'EOF'
#!/bin/bash

# SERVER_AWG_NIC="awg0"
SERVER_AWG_NIC="awg0.sing-box"

if [ $(sudo awg show | wc -l) -eq 0 ]; then
    echo "$(date): ${SERVER_AWG_NIC} is down, being up..." | sudo tee -a /var/log/awg-quick-cron.log
    sudo awg-quick up ${SERVER_AWG_NIC}
fi
EOF

    chmod +x /usr/local/bin/awg-quick-cron.sh >/dev/null 2>&1

    echo "NOTICE:"
    echo "  - Add a new cron schedule?"
    echo ""
    echo '      (crontab -l 2>/dev/null; echo "* * * * * /usr/local/bin/awg-quick-cron.sh") | crontab -'
    echo ""
    echo "  - Edit it again?"
    echo ""
    echo "      crontab -e"
    echo ""
    exit 0
}

function sing_box_run_cron() {
    cat >/usr/local/bin/sing-box-run-cron.sh <<'EOF'
#!/bin/bash

if [ $(ps aux | grep "sing-box run -c /etc/sing-box/" | wc -l) -eq 1 ]; then
    echo "$(date): sing-box is closed, reopening..." | sudo tee -a /var/log/sing-box-run-cron.log
    sudo sing-box run -c /etc/sing-box/config.obfs.json5
fi
EOF

    chmod +x /usr/local/bin/sing-box-run-cron.sh >/dev/null 2>&1

    echo "NOTICE:"
    echo "  - Add a new cron schedule?"
    echo ""
    echo '      (crontab -l 2>/dev/null; echo "* * * * * /usr/local/bin/sing-box-run-cron.sh") | crontab -'
    echo ""
    echo "  - Edit it again?"
    echo ""
    echo "      crontab -e"
    echo ""
    exit 0
}

function help() {
    cat <<EOF
USAGE
    bash sing-box.sh [OPTION]

OPTION
    -h, --help                Show help manual
    -i, --install             Install "sing-box-1.15.0-alpha.15-linux"
    -ga, --generate-amneziawg Generate 3[/2] files: "awg0.sing-box.conf" and "config[.ipv4].obfs.json5"
    -r, --remove              Uninstall sing-box and remove all configuration files
    -aa, --add-amneziawg      Add a "awg-quick up awg0.sing-box" cron schedule
EOF
    exit 0
}

function main() {
    distribution
    root

    if [ "$#" -eq 0 ]; then
        help
    fi

    while [ "$#" -gt 0 ]; do
        case "$1" in
            -h|--help)
                help
                ;;
            -i|--install)
                install
                ;;
            -ga|--generate-amneziawg)
                generate_amneziawg
                ;;
            -r|--remove)
                remove
                ;;
            -aa|--add-amneziawg)
                awg_quick_cron
                ;;
            *)
                echo "ERROR: Invalid option \"$1\"!"
                exit 1
                ;;
        esac
        shift
    done
}

main "$@"
