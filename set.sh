#!/bin/sh
#===============================================================================
#  Alpine + ska196/sing-box (sb64.sh) 专用
#  Hysteria2 前置 → 落地 自动配置脚本
#  版本: 2026-12-31
#===============================================================================

set -e

# 颜色
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

clear
echo -e "${BLUE}==============================================================${NC}"
echo -e "${BLUE}   Alpine + ska196/sing-box  Hysteria2 前置→落地 配置脚本${NC}"
echo -e "${BLUE}==============================================================${NC}"
echo

#-----------------------------
# 1. 检查 root
#-----------------------------
if [ "$(id -u)" -ne 0 ]; then
  echo -e "${RED}请使用 root 用户运行此脚本${NC}"
    exit 1
    fi

    #-----------------------------
    # 2. 自动寻找配置文件
    #-----------------------------
    echo -e "${CYAN}[1/7] 正在寻找 sing-box 配置文件...${NC}"

    CONFIG=""
    for path in \
      /etc/sing-box/config.json \
        /usr/local/etc/sing-box/config.json \
          /opt/sing-box/config.json \
            /root/sing-box/config.json \
              /etc/s-box/config.json \
                ./config.json
                do
                  if [ -f "$path" ]; then
                      CONFIG="$path"
                          break
                            fi
                            done

                            if [ -z "$CONFIG" ]; then
                              echo -e "${RED}错误：未找到 sing-box 配置文件！${NC}"
                                echo "请确认已使用 sb64.sh 正确安装，或手动指定配置文件路径。"
                                  exit 1
                                  fi

                                  echo -e "${GREEN}✓ 找到配置文件：${YELLOW}$CONFIG${NC}"
                                  echo

                                  #-----------------------------
                                  # 3. 备份
                                  #-----------------------------
                                  echo -e "${CYAN}[2/7] 正在备份原配置...${NC}"
                                  BACKUP="${CONFIG}.bak.$(date +%Y%m%d_%H%M%S)"
                                  cp -a "$CONFIG" "$BACKUP"
                                  echo -e "${GREEN}✓ 备份完成：${YELLOW}$BACKUP${NC}"
                                  echo

                                  #-----------------------------
                                  # 4. 收集落地信息
                                  #-----------------------------
                                  echo -e "${CYAN}[3/7] 请输入落地节点（Hysteria2）信息${NC}"
                                  echo -e "${YELLOW}（直接回车可跳过可选项目）${NC}"
                                  echo

                                  printf "落地服务器地址 (IP 或 域名) : "
                                  read LANDING_SERVER
                                  [ -z "$LANDING_SERVER" ] && { echo -e "${RED}服务器地址不能为空${NC}"; exit 1; }

                                  printf "落地端口 (例如 60002)      : "
                                  read LANDING_PORT
                                  [ -z "$LANDING_PORT" ] && { echo -e "${RED}端口不能为空${NC}"; exit 1; }

                                  printf "落地密码                    : "
                                  read LANDING_PASSWORD
                                  [ -z "$LANDING_PASSWORD" ] && { echo -e "${RED}密码不能为空${NC}"; exit 1; }

                                  printf "落地 SNI (如 www.npmjs.com) : "
                                  read LANDING_SNI
                                  [ -z "$LANDING_SNI" ] && LANDING_SNI="www.npmjs.com"

                                  printf "上行带宽 Mbps (可留空)      : "
                                  read UP_MBPS

                                  printf "下行带宽 Mbps (可留空)      : "
                                  read DOWN_MBPS

                                  printf "是否启用 salamander 混淆？(y/N): "
                                  read USE_OBFS

                                  OBFS_PASSWORD=""
                                  if [ "$USE_OBFS" = "y" ] || [ "$USE_OBFS" = "Y" ]; then
                                    printf "混淆密码                    : "
                                      read OBFS_PASSWORD
                                        [ -z "$OBFS_PASSWORD" ] && { echo -e "${RED}启用混淆时必须填写密码${NC}"; exit 1; }
                                        fi

                                        echo
                                        echo -e "${CYAN}[4/7] 正在生成并写入配置...${NC}"

                                        #-----------------------------
                                        # 5. 确保有 python3
                                        #-----------------------------
                                        if ! command -v python3 >/dev/null 2>&1; then
                                          echo -e "${YELLOW}未检测到 python3，正在安装...${NC}"
                                            apk add --no-cache python3 >/dev/null 2>&1 || {
                                                echo -e "${RED}安装 python3 失败，请手动执行：apk add python3${NC}"
                                                    exit 1
                                                      }
                                                      fi

                                                      #-----------------------------
                                                      # 6. 使用 python3 安全修改配置
                                                      #-----------------------------
                                                      python3 - "$CONFIG" "$LANDING_SERVER" "$LANDING_PORT" "$LANDING_PASSWORD" "$LANDING_SNI" "$UP_MBPS" "$DOWN_MBPS" "$USE_OBFS" "$OBFS_PASSWORD" << 'PYTHON_SCRIPT'
                                                      import json
                                                      import sys
                                                      import os

                                                      config_path   = sys.argv[1]
                                                      server        = sys.argv[2]
                                                      port          = sys.argv[3]
                                                      password      = sys.argv[4]
                                                      sni           = sys.argv[5]
                                                      up_mbps       = sys.argv[6].strip()
                                                      down_mbps     = sys.argv[7].strip()
                                                      use_obfs      = sys.argv[8].lower()
                                                      obfs_password = sys.argv[9]

                                                      with open(config_path, "r", encoding="utf-8") as f:
                                                          cfg = json.load(f)

                                                          # 确保必要结构存在
                                                          if "outbounds" not in cfg:
                                                              cfg["outbounds"] = []
                                                              if "route" not in cfg:
                                                                  cfg["route"] = {}

                                                                  # 删除已存在的 to-landing（避免重复）
                                                                  cfg["outbounds"] = [ob for ob in cfg["outbounds"] if ob.get("tag") != "to-landing"]

                                                                  # 构建落地 outbound
                                                                  landing = {
                                                                      "type": "hysteria2",
                                                                          "tag": "to-landing",
                                                                              "server": server,
                                                                                  "server_port": int(port),
                                                                                      "password": password,
                                                                                          "tls": {
                                                                                                  "enabled": True,