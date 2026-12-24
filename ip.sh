#!/usr/bin/env bash

SCRIPT_VERSION="v2026.12.23"
PROJECT_URL="https://github.com/Stance-git/ip-quality"

if ((BASH_VERSINFO[0] < 4)); then
    echo "ERROR: Bash 4.0 or higher is required!" >&2
    exit 1
fi

# ----------------------------- ANSI Styling -----------------------------------
Font_B="\033[1m"
Font_D="\033[2m"
Font_I="\033[3m"
Font_Red="\033[31m"
Font_Green="\033[32m"
Font_Yellow="\033[33m"
Font_Cyan="\033[36m"
Font_White="\033[37m"
Back_Red="\033[41m"
Back_Green="\033[42m"
Back_Yellow="\033[43m"
Font_Suffix="\033[0m"
Font_LineClear="\033[2K"

# ----------------------------- Global State -----------------------------------
LANG_CODE="cn"
FULL_IP=0
MODE_JSON=0
MODE_OUTPUT=0
OUTPUT_FILE=""
MODE_NO_DEP=0
MODE_YES_DEP=0
SKIP_MAIL=0
UPLOAD_IMG=0
ALLOW_HTTP=0
REGION_OPT="auto"

CHECK_V4=1
CHECK_V6=1
HAS_V4=0
HAS_V6=0
IPV4=""
IPV6=""
USE_NIC=""
RAW_PROXY=""
PROXY_LOCAL=""
PROXY_REMOTE=""
PROXY_IS_SOCKS=0

UA_CHROME="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/136.0.0.0 Safari/537.36"
UA_ANDROID="Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/136.0.0.0 Mobile Safari/537.36"
SEC_CH_UA='"Google Chrome";v="136", "Chromium";v="136", "Not.A/Brand";v="99"'

MAIN_PID=$$
SPINNER_PID=""
WORK_ROOT=""
JSON_REPORTS=()

declare -A L

# ----------------------------- Cleanup & Spinner ------------------------------
cleanup_all() {
    stop_spinner
    if [[ -n "$WORK_ROOT" && -d "$WORK_ROOT" ]]; then
        rm -rf "$WORK_ROOT"
    fi
}
trap 'cleanup_all' EXIT
trap 'cleanup_all; exit 130' INT TERM

start_spinner() {
    local ip_label="$1" msg="$2" pct="$3"
    stop_spinner
    [[ $MODE_JSON -eq 1 || ! -t 2 ]] && return 0
    (
        local frames=("⠋" "⠙" "⠹" "⠸" "⠼" "⠴" "⠦" "⠧" "⠇" "⠏")
        local idx=0
        while kill -0 "$MAIN_PID" 2>/dev/null; do
            printf "\r${Font_LineClear}${Font_Cyan}${Font_B}[%s]# %s ${frames[idx]} %02d%%${Font_Suffix}" \
                "$ip_label" "$msg" "$pct" >&2
            idx=$(((idx + 1) % 10))
            sleep 0.1 2>/dev/null || sleep 1
        done
    ) &
    SPINNER_PID=$!
    disown "$SPINNER_PID" 2>/dev/null || true
}

stop_spinner() {
    if [[ -n "$SPINNER_PID" ]]; then
        kill "$SPINNER_PID" 2>/dev/null || true
        wait "$SPINNER_PID" 2>/dev/null || true
        SPINNER_PID=""
        [[ $MODE_JSON -eq 0 && -t 2 ]] && printf "\r${Font_LineClear}" >&2
    fi
}

# ----------------------------- Language Strings -------------------------------
init_lang() {
    if [[ "$LANG_CODE" == "en" ]]; then
        L[err_param]="ERROR: Invalid or conflicting parameters!"
        L[err_dep]="ERROR: Missing required dependencies (curl, jq). Run as root or with -y."
        L[err_nic]="ERROR: Specified interface or source IP is unavailable!"
        L[err_proxy]="ERROR: Specified proxy is unreachable or not working!"
        L[err_out_exists]="ERROR: Output file already exists!"
        L[err_out_write]="ERROR: Output file is not writable!"
        L[err_v4]="ERROR: IPv4 connectivity is not available!"
        L[err_v6]="ERROR: IPv6 connectivity is not available!"
        L[err_net]="ERROR: No public IPv4 or IPv6 egress detected!"

        L[prog_db]="Checking IP quality databases ..."
        L[prog_media]="Checking global streaming & AI services ..."
        L[prog_reg]="Checking regional streaming unlock ..."
        L[prog_mail]="Checking mail port 25 & DNSBL blacklists ..."
        L[prog_img]="Generating & uploading PNG report image ..."
        L[img_url]="Report Image: "

        L[head_title]="IP QUALITY & UNLOCK REPORT: "
        L[head_title_short]="IP QUALITY REPORT: "
        L[head_ver]="Version: $SCRIPT_VERSION"
        L[head_time_raw]=$(date -u +"%Y-%m-%d %H:%M:%S UTC")
        L[head_time]="Report Time: ${L[head_time_raw]}"
        L[head_repo_lbl]="Project: "

        L[s1_title]="1. Basic Information"
        L[s1_asn]="ASN:                "
        L[s1_noasn]="Not Assigned"
        L[s1_org]="Organization:       "
        L[s1_l2]="Prefix Assignment:  "
        L[s1_hist]="Prefix History:     "
        L[s1_lease_tag]="IP Lease"
        L[s1_alloc_tag]=" Alloc"
        L[s1_now_tag]="Now"
        L[s1_loc]="Coordinates:        "
        L[s1_map]="Map Link:           "
        L[s1_city]="City:               "
        L[s1_country]="Actual Region:      "
        L[s1_reg]="Registered Region:  "
        L[s1_tz]="Time Zone:          "
        L[s1_ggeo]="Google Geo:         "
        L[s1_mgeo]="Meta Geo:           "
        L[s1_attr]="IP Attributes:      "
        L[s1_native]=" Native IP "
        L[s1_bcast]=" Broadcast "
        L[s1_dual_isp]=" Dual-ISP Residential "
        L[s1_isp]=" Residential ISP "
        L[s1_single_host]=" Single-ISP Hosting "
        L[s1_hosting]=" Datacenter / Cloud "

        L[s2_title]="2. IP Type Attributes"
        L[s2_db]="Database:  "
        L[s2_use]="Usage:     "
        L[s2_com]="Company:   "

        L[s3_title]="3. Risk Score"
        L[s3_range]="${Font_Cyan}Levels:         ${Font_I}${Font_White}${Back_Green}VeryLow     Low ${Back_Yellow}     Medium     ${Back_Red} High   VeryHigh${Font_Suffix}"
        L[s3_colon]=": "
        L[r_vlow]="${Font_Green}${Font_B}VeryLow${Font_Suffix}"
        L[r_low]="${Font_Green}${Font_B}Low${Font_Suffix}"
        L[r_med]="${Font_Yellow}${Font_B}Medium${Font_Suffix}"
        L[r_elev]="${Font_Yellow}${Font_B}Elevated${Font_Suffix}"
        L[r_high]="${Font_Red}${Font_B}High${Font_Suffix}"
        L[r_vhigh]="${Font_Red}${Font_B}VeryHigh${Font_Suffix}"

        L[s4_title]="4. Risk Factors"
        L[s4_db]="DB:     "
        L[s4_cc]="Region: "
        L[s4_proxy]="Proxy:  "
        L[s4_tor]="Tor:    "
        L[s4_vpn]="VPN:    "
        L[s4_srv]="Server: "
        L[s4_abuse]="Abuser: "
        L[s4_bot]="Robot:  "
        L[f_yes]="${Font_Red}${Font_B}Yes ${Font_Suffix}"
        L[f_no]="${Font_Green}${Font_B} No ${Font_Suffix}"
        L[f_na]="${Font_D} N/A${Font_Suffix}"

        L[s5_title]="5. Streaming & AI Services Unlock Check"
        L[s5_global]="   [Global Streaming & Social]"
        L[s5_ai]="   [AI Services]"
        L[s5_reg_prefix]="   [Regional Streaming Auto-Check: "
        L[s5_svc]="Service: "
        L[s5_st]="Status:  "
        L[s5_loc]="Region:  "
        L[s5_type]="Method:  "

        L[s6_title]="6. Email Connectivity & Reputation Check"
        L[s6_p25]="Port 25 Outbound:   "
        L[s6_p25_ok]="${Font_Green}Available (ESMTP Handshake OK)${Font_Suffix}"
        L[s6_p25_no]="${Font_Red}Blocked (Outbound Timeout/Refused)${Font_Suffix}"
        L[s6_p25_rej]="${Font_Yellow}Port Open, Policy/RBL Rejected (421/554)${Font_Suffix}"
        L[s6_p25_px_no]="${Font_Red}Blocked (Proxy or Remote Node Restricts Port 25)${Font_Suffix}"
        L[s6_p25_listen]=" ${Font_D}[Local :25 listened; tested via ephemeral port]${Font_Suffix}"
        L[s6_rdns]="Mail rDNS/FCrDNS:   "
        L[s6_conn]="Direct MX Delivery: "
        L[s6_unreach]="${Font_Red}All Tested Remote MX Port 25 Unreachable${Font_Suffix}"
        L[s6_webs]="Mail Check Sites:   "
        L[s6_dnsbl]="DNSBL Matrix:       "
        L[s6_bl_total]="${Font_Cyan}Checked ${Font_B}"
        L[s6_bl_clean]="${Font_Green}Clean ${Font_B}"
        L[s6_bl_mark]="${Font_Yellow}Policy/Mark ${Font_B}"
        L[s6_bl_hit]="${Font_Red}Listed ${Font_B}"
        L[s6_bl_hits_lbl]="Listed RBLs:        "
    else
        L[err_param]="错误：参数无效或存在冲突！"
        L[err_dep]="错误：缺少必要依赖 (curl, jq)，请使用 root 运行或添加 -y 自动安装！"
        L[err_nic]="错误：指定的网卡或出口 IP 无效或不可用！"
        L[err_proxy]="错误：指定的代理服务器无法连接或不可用！"
        L[err_out_exists]="错误：指定的输出文件已存在！"
        L[err_out_write]="错误：指定的输出文件路径不可写！"
        L[err_v4]="错误：IPv4 网络不可用！"
        L[err_v6]="错误：IPv6 网络不可用！"
        L[err_net]="错误：未能检测到可用的公网 IPv4 或 IPv6 出口！"

        L[prog_db]="正在聚合多源 IP 质量数据库 ..."
        L[prog_media]="正在检测跨国流媒体及 AI 服务 ..."
        L[prog_reg]="正在按所属地区智能检测流媒体解锁 ..."
        L[prog_mail]="正在检测邮局连通性及 DNSBL 黑名单 ..."
        L[prog_img]="正在生成并上传 PNG 报告图片 ..."
        L[img_url]="报告图片："

        L[head_title]="IP质量与解锁体检报告："
        L[head_title_short]="IP质量报告："
        L[head_ver]="脚本版本：$SCRIPT_VERSION"
        L[head_time_raw]=$(TZ="Asia/Shanghai" date +"%Y-%m-%d %H:%M:%S CST")
        L[head_time]="报告时间：${L[head_time_raw]}"
        L[head_repo_lbl]="项目地址："

        L[s1_title]="一、基础信息"
        L[s1_asn]="自治系统号：    "
        L[s1_noasn]="未分配"
        L[s1_org]="组织：          "
        L[s1_l2]="网段归属：      "
        L[s1_hist]="网段历史：      "
        L[s1_lease_tag]="网段租赁"
        L[s1_alloc_tag]="分配"
        L[s1_now_tag]="至今"
        L[s1_loc]="坐标：          "
        L[s1_map]="地图：          "
        L[s1_city]="城市：          "
        L[s1_country]="使用地：        "
        L[s1_reg]="注册地：        "
        L[s1_tz]="时区：          "
        L[s1_ggeo]="Google定位：    "
        L[s1_mgeo]="Meta定位：      "
        L[s1_attr]="IP属性：        "
        L[s1_native]=" 原生IP "
        L[s1_bcast]=" 广播IP "
        L[s1_dual_isp]=" 双ISP家宽 "
        L[s1_isp]=" 家宽ISP "
        L[s1_single_host]=" 单ISP托管 "
        L[s1_hosting]=" 机房/云托管 "

        L[s2_title]="二、IP类型属性"
        L[s2_db]="数据库：   "
        L[s2_use]="使用类型： "
        L[s2_com]="公司类型： "

        L[s3_title]="三、风险评分"
        L[s3_range]="${Font_Cyan}风险等级：      ${Font_I}${Font_White}${Back_Green}极低         低 ${Back_Yellow}      中等      ${Back_Red} 高         极高${Font_Suffix}"
        L[s3_colon]="："
        L[r_vlow]="${Font_Green}${Font_B}极低风险${Font_Suffix}"
        L[r_low]="${Font_Green}${Font_B}低风险${Font_Suffix}"
        L[r_med]="${Font_Yellow}${Font_B}中风险${Font_Suffix}"
        L[r_elev]="${Font_Yellow}${Font_B}较高风险${Font_Suffix}"
        L[r_high]="${Font_Red}${Font_B}高风险${Font_Suffix}"
        L[r_vhigh]="${Font_Red}${Font_B}极高风险${Font_Suffix}"

        L[s4_title]="四、风险因子"
        L[s4_db]="库：    "
        L[s4_cc]="地区：  "
        L[s4_proxy]="代理：  "
        L[s4_tor]="Tor：   "
        L[s4_vpn]="VPN：   "
        L[s4_srv]="服务器："
        L[s4_abuse]="滥用：  "
        L[s4_bot]="机器人："
        L[f_yes]="${Font_Red}${Font_B} 是 ${Font_Suffix}"
        L[f_no]="${Font_Green}${Font_B} 否 ${Font_Suffix}"
        L[f_na]="${Font_D} 无 ${Font_Suffix}"

        L[s5_title]="五、流媒体及AI服务解锁检测"
        L[s5_global]="   [跨国流媒体与社交平台]"
        L[s5_ai]="   [AI 服务]"
        L[s5_reg_prefix]="   [地区流媒体智能解锁："
        L[s5_svc]="服务商： "
        L[s5_st]="状态：   "
        L[s5_loc]="地区：   "
        L[s5_type]="方式：   "

        L[s6_title]="六、邮局连通性及邮件信誉检测"
        L[s6_p25]="25端口投递出站："
        L[s6_p25_ok]="${Font_Green}可用（ESMTP 握手正常）${Font_Suffix}"
        L[s6_p25_no]="${Font_Red}阻断（出站连接超时/拒绝）${Font_Suffix}"
        L[s6_p25_rej]="${Font_Yellow}端口连通，但被远端邮局策略拒收 (421/554)${Font_Suffix}"
        L[s6_p25_px_no]="${Font_Red}不可达（代理或远端节点阻断 25 端口）${Font_Suffix}"
        L[s6_p25_listen]=" ${Font_D}[本机已监听25端口，通过临时源端口实测出站]${Font_Suffix}"
        L[s6_rdns]="邮局rDNS校验：  "
        L[s6_conn]="主流邮局直投：  "
        L[s6_unreach]="${Font_Red}所有测试邮局远端 25 端口均不可达${Font_Suffix}"
        L[s6_webs]="邮件检查平台：  "
        L[s6_dnsbl]="DNSBL黑名单库： "
        L[s6_bl_total]="${Font_Cyan}有效 ${Font_B}"
        L[s6_bl_clean]="${Font_Green}正常 ${Font_B}"
        L[s6_bl_mark]="${Font_Yellow}策略标记 ${Font_B}"
        L[s6_bl_hit]="${Font_Red}黑名单 ${Font_B}"
        L[s6_bl_hits_lbl]="命中黑名单：    "
    fi
}

show_help() {
    cat <<EOF
IP QUALITY & STREAMING/AI UNLOCK CHECK SCRIPT ($SCRIPT_VERSION)${PROJECT_URL:+$'\n'Project: $PROJECT_URL}
Usage:
  bash ip.sh [options]

Options:
  -4                   Test IPv4 only / 仅测试 IPv4
  -6                   Test IPv6 only / 仅测试 IPv6
  -f                   Show full IP address / 报告展示完整 IP 地址
  -i <iface|ip>        Specify network interface or outbound IP / 指定检测网卡或出口 IP
  -x <proxy_url>       Specify HTTP/HTTPS/SOCKS5 proxy / 指定代理 (e.g. socks5://user:pass@host:port)
  -l <cn|en>           Specify report language (default: cn) / 指定报告语言
  -E                   Shortcut for English output (-l en) / 英文报告输出
  -R <region>          Regional unlock suite: auto (default), us, jp, tw, hk, sg, kr, gb, eu, au, cn, none
                       指定地区流媒体检测分区（默认 auto 自动识别地区，none 跳过分区检测）
  -S                   Skip Port 25 SMTP & DNSBL checks / 跳过邮局与黑名单检测
  -I, --no-img         Disable report image generation & upload (default) / 关闭报告图片生成与上传（默认）
  --upload-img         Enable report image generation & upload to third-party hosts / 启用上传报告图片至第三方图床
  --allow-http         Allow plaintext HTTP fallback probe (ip-api.com) / 允许明文 HTTP 检测接口 (ip-api.com)
  -j                   Output JSON report to stdout / 输出 JSON 结果
  -o <filepath>        Save report (.ansi / .json / .svg / .txt) / 保存报告至文件
  -n                   Skip dependency check / 跳过依赖检查
  -y                   Auto-install missing dependencies / 自动安装缺失依赖
  -h                   Show this help message / 显示帮助信息
EOF
    exit 0
}

# ----------------------------- Badges & Formatting ----------------------------
# Section 2 badges: 10 display columns (1 space + 8-col colored block + 1 space)
type_badge() {
    local kind="${1,,}"
    if [[ "$LANG_CODE" == "en" ]]; then
        case "$kind" in
            isp|residential|lineisp|consumer*|fixed_broadband|isp_network)
                printf " ${Back_Green}${Font_White}${Font_B}  ISP   ${Font_Suffix} " ;;
            mobile|wireless|mob|cellular|mobile_carrier)
                printf " ${Back_Green}${Font_White}${Font_B} Mobile ${Font_Suffix} " ;;
            proxy|vpn*|tor*|residential_proxy|datacenter_proxy|public_proxy|web_proxy)
                printf " ${Back_Red}${Font_White}${Font_B} Proxy  ${Font_Suffix} " ;;
            hosting|dch|datacenter*|server|public_cloud|cloud)
                printf " ${Back_Red}${Font_White}${Font_B}Hosting ${Font_Suffix} " ;;
            cdn|content*)
                printf " ${Back_Red}${Font_White}${Font_B}  CDN   ${Font_Suffix} " ;;
            spider|ses|crawler|bot*)
                printf " ${Back_Red}${Font_White}${Font_B} Spider ${Font_Suffix} " ;;
            business|com|commercial|corporate|business_broadband)
                printf " ${Back_Yellow}${Font_White}${Font_B}Business${Font_Suffix} " ;;
            education|edu|educational)
                printf " ${Back_Yellow}${Font_White}${Font_B}  Edu   ${Font_Suffix} " ;;
            government|gov)
                printf " ${Back_Yellow}${Font_White}${Font_B}  Gov   ${Font_Suffix} " ;;
            banking)
                printf " ${Back_Yellow}${Font_White}${Font_B}Banking ${Font_Suffix} " ;;
            organization|org)
                printf " ${Back_Yellow}${Font_White}${Font_B}  Org   ${Font_Suffix} " ;;
            ""|null|unknown|na)
                printf " ${Font_D}%s${Font_Suffix} " "$(center_ascii "-" 8)" ;;
            *)
                printf " ${Back_Yellow}${Font_White}${Font_B} Other  ${Font_Suffix} " ;;
        esac
    else
        case "$kind" in
            isp|residential|lineisp|consumer*|fixed_broadband|isp_network)
                printf " ${Back_Green}${Font_White}${Font_B}  家宽  ${Font_Suffix} " ;;
            mobile|wireless|mob|cellular|mobile_carrier)
                printf " ${Back_Green}${Font_White}${Font_B}  手机  ${Font_Suffix} " ;;
            residential_proxy)
                printf " ${Back_Red}${Font_White}${Font_B}家宽代理${Font_Suffix} " ;;
            proxy|vpn*|tor*|datacenter_proxy|public_proxy|web_proxy)
                printf " ${Back_Red}${Font_White}${Font_B}  代理  ${Font_Suffix} " ;;
            hosting|dch|datacenter*|server|public_cloud|cloud)
                printf " ${Back_Red}${Font_White}${Font_B}  机房  ${Font_Suffix} " ;;
            cdn|content*)
                printf " ${Back_Red}${Font_White}${Font_B}  CDN   ${Font_Suffix} " ;;
            spider|ses|crawler|bot*)
                printf " ${Back_Red}${Font_White}${Font_B}  蜘蛛  ${Font_Suffix} " ;;
            business|com|commercial|corporate|business_broadband)
                printf " ${Back_Yellow}${Font_White}${Font_B}  商业  ${Font_Suffix} " ;;
            education|edu|educational)
                printf " ${Back_Yellow}${Font_White}${Font_B}  教育  ${Font_Suffix} " ;;
            government|gov)
                printf " ${Back_Yellow}${Font_White}${Font_B}  政府  ${Font_Suffix} " ;;
            banking)
                printf " ${Back_Yellow}${Font_White}${Font_B}  银行  ${Font_Suffix} " ;;
            organization|org)
                printf " ${Back_Yellow}${Font_White}${Font_B}  组织  ${Font_Suffix} " ;;
            ""|null|unknown|na)
                printf " ${Font_D}%s${Font_Suffix} " "$(center_ascii "-" 8)" ;;
            *)
                printf " ${Back_Yellow}${Font_White}${Font_B}  其他  ${Font_Suffix} " ;;
        esac
    fi
}

# Section 5 badges: 9 display columns (8-col colored block + 1 trailing space)
media_badge() {
    local st="$1"
    if [[ "$LANG_CODE" == "en" ]]; then
        case "$st" in
            yes)     printf "${Back_Green}${Font_White}  Yes   ${Font_Suffix} " ;;
            no)      printf "${Back_Red}${Font_White} Block  ${Font_Suffix} " ;;
            bad)     printf "${Back_Red}${Font_White} Failed ${Font_Suffix} " ;;
            cn)      printf "${Back_Red}${Font_White} China  ${Font_Suffix} " ;;
            noprem)  printf "${Back_Red}${Font_White}NoPrem. ${Font_Suffix} " ;;
            org)     printf "${Back_Yellow}${Font_White}NF.Only ${Font_Suffix} " ;;
            web)     printf "${Back_Yellow}${Font_White}WebOnly ${Font_Suffix} " ;;
            app)     printf "${Back_Yellow}${Font_White}APPOnly ${Font_Suffix} " ;;
            idc)     printf "${Back_Yellow}${Font_White}  IDC   ${Font_Suffix} " ;;
            limited) printf "${Back_Yellow}${Font_White}Limited ${Font_Suffix} " ;;
            captcha) printf "${Back_Yellow}${Font_White}CAPTCHA ${Font_Suffix} " ;;
            pending) printf "${Back_Yellow}${Font_White}Pending ${Font_Suffix} " ;;
            noipv6)  printf "${Back_Yellow}${Font_White}No IPv6 ${Font_Suffix} " ;;
            native)  printf "${Back_Green}${Font_White} Native ${Font_Suffix} " ;;
            dns)     printf "${Back_Yellow}${Font_White} ViaDNS ${Font_Suffix} " ;;
            *)       printf "${Font_D}%s${Font_Suffix} " "$(center_ascii "-" 8)" ;;
        esac
    else
        case "$st" in
            yes)     printf "${Back_Green}${Font_White}  解锁  ${Font_Suffix} " ;;
            no)      printf "${Back_Red}${Font_White}  屏蔽  ${Font_Suffix} " ;;
            bad)     printf "${Back_Red}${Font_White}  失败  ${Font_Suffix} " ;;
            cn)      printf "${Back_Red}${Font_White}  中国  ${Font_Suffix} " ;;
            noprem)  printf "${Back_Red}${Font_White} 禁会员 ${Font_Suffix} " ;;
            org)     printf "${Back_Yellow}${Font_White} 仅自制 ${Font_Suffix} " ;;
            web)     printf "${Back_Yellow}${Font_White} 仅网页 ${Font_Suffix} " ;;
            app)     printf "${Back_Yellow}${Font_White} 仅APP  ${Font_Suffix} " ;;
            idc)     printf "${Back_Yellow}${Font_White}  机房  ${Font_Suffix} " ;;
            limited) printf "${Back_Yellow}${Font_White} 受约束 ${Font_Suffix} " ;;
            captcha) printf "${Back_Yellow}${Font_White} 需验证 ${Font_Suffix} " ;;
            pending) printf "${Back_Yellow}${Font_White} 待支持 ${Font_Suffix} " ;;
            noipv6)  printf "${Back_Yellow}${Font_White} 无IPv6 ${Font_Suffix} " ;;
            native)  printf "${Back_Green}${Font_White}  原生  ${Font_Suffix} " ;;
            dns)     printf "${Back_Yellow}${Font_White}  DNS   ${Font_Suffix} " ;;
            *)       printf "${Font_D}%s${Font_Suffix} " "$(center_ascii "-" 8)" ;;
        esac
    fi
}

# Center ASCII string inside W columns
center_ascii() {
    local txt="$1" width="$2"
    local len=${#txt}
    if ((len >= width)); then
        printf "%s" "${txt:0:width}"
        return
    fi
    local left=$(((width - len) / 2))
    local right=$((width - len - left))
    printf "%*s%s%*s" "$left" "" "$txt" "$right" ""
}

# Format region tag (e.g. "US" -> 8-col centered "[US]" + 1 trailing space = 9 cols)
fmt_region_cell() {
    local reg="$1"
    if [[ -z "$reg" || "$reg" == "null" || "$reg" == "-" ]]; then
        printf "${Font_Suffix}${Font_D}%s${Font_Suffix}${Font_Green} " "$(center_ascii "-" 8)"
        return
    fi
    local tag="[$reg]"
    printf "%s " "$(center_ascii "$tag" 8)"
}

# Strip ANSI escape sequences and trim
clean_ansi() {
    printf '%s' "$1" | sed -E $'s/\x1b\\[[0-9;]*[a-zA-Z]//g; s/\\\\033\\[[0-9;]*m//g; s/^[[:space:]]+//; s/[[:space:]]+$//'
}

# Terminal display width (ASCII/Latin=1, combining=0, CJK/Fullwidth=2)
display_width() {
    local expanded
    expanded=$(printf '%b' "$1")
    LC_ALL=C awk '
    BEGIN {
        for (i = 1; i < 256; i++) ord[sprintf("%c", i)] = i
    }
    function char_step(s, idx, slen,   b1, b2, b3) {
        b1 = ord[substr(s, idx, 1)] + 0
        if (b1 < 32 || b1 == 127) { STEP_LEN = 1; STEP_W = (b1 == 9 ? 1 : 0); return }
        if (b1 < 128) { STEP_LEN = 1; STEP_W = 1; return }
        if (b1 >= 192 && b1 < 224) {
            STEP_LEN = (idx + 1 <= slen ? 2 : 1)
            b2 = (STEP_LEN == 2 ? ord[substr(s, idx + 1, 1)] + 0 : 0)
            STEP_W = (b1 == 204 || (b1 == 205 && b2 < 176)) ? 0 : 1
            return
        }
        if (b1 >= 224 && b1 < 240) {
            if (idx + 2 > slen) { STEP_LEN = 1; STEP_W = 1; return }
            STEP_LEN = 3
            b2 = ord[substr(s, idx + 1, 1)] + 0
            b3 = ord[substr(s, idx + 2, 1)] + 0
            if ((b1 == 226 && b2 == 128 && b3 >= 139 && b3 <= 143) ||
                (b1 == 239 && b2 == 184 && b3 <= 143) ||
                (b1 == 239 && b2 == 187 && b3 == 191)) { STEP_W = 0; return }
            if ((b1 == 225 && (b2 == 132 || (b2 == 133 && b3 <= 159))) ||
                (b1 == 226 && b2 >= 186) ||
                (b1 >= 227 && b1 <= 233) ||
                (b1 == 234 && (b2 <= 147 || b2 >= 176)) ||
                (b1 >= 235 && b1 <= 236) ||
                (b1 == 237 && b2 <= 158) ||
                (b1 == 239 && ((b2 >= 164 && b2 <= 171) ||
                               (b2 == 184 && b3 >= 144) ||
                               (b2 == 185 && b3 <= 175) ||
                               (b2 == 188 && b3 >= 129) ||
                               (b2 == 189 && b3 <= 160) ||
                               (b2 == 191 && b3 >= 160 && b3 <= 166)))) {
                STEP_W = 2; return
            }
            STEP_W = 1; return
        }
        if (b1 >= 240) {
            STEP_LEN = (idx + 3 <= slen ? 4 : 1)
            STEP_W = 2; return
        }
        STEP_LEN = 1; STEP_W = 1
    }
    {
        s = $0
        slen = length(s)
        idx = 1
        while (idx <= slen) {
            b1 = ord[substr(s, idx, 1)] + 0
            if (b1 == 27 && substr(s, idx + 1, 1) == "[") {
                j = idx + 2
                while (j <= slen) {
                    ch = substr(s, j, 1)
                    if ((ch >= "0" && ch <= "9") || ch == ";") j++
                    else break
                }
                idx = j + 1
                continue
            }
            char_step(s, idx, slen)
            total += STEP_W
            idx += STEP_LEN
        }
    }
    END { print total + 0 }' <<<"$expanded"
}

center_line_72() {
    local text="$1"
    local w
    w=$(display_width "$text")
    local pad=$(((72 - w) / 2))
    ((pad < 0)) && pad=0
    printf "%*s%b\n" "$pad" "" "$text"
}

# Wrap plain UTF-8 text to at most MAX_W display columns (ASCII/Latin-2B=1, CJK=2)
wrap_text_cols() {
    local max_w="${1:-48}" text="$2"
    LC_ALL=C awk -v MAX_W="$max_w" '
    BEGIN {
        for (i = 1; i < 256; i++) ord[sprintf("%c", i)] = i
    }
    function char_step(s, idx, slen,   b1, b2, b3) {
        b1 = ord[substr(s, idx, 1)] + 0
        if (b1 < 32 || b1 == 127) { STEP_LEN = 1; STEP_W = (b1 == 9 ? 1 : 0); return }
        if (b1 < 128) { STEP_LEN = 1; STEP_W = 1; return }
        if (b1 >= 192 && b1 < 224) {
            STEP_LEN = (idx + 1 <= slen ? 2 : 1)
            b2 = (STEP_LEN == 2 ? ord[substr(s, idx + 1, 1)] + 0 : 0)
            STEP_W = (b1 == 204 || (b1 == 205 && b2 < 176)) ? 0 : 1
            return
        }
        if (b1 >= 224 && b1 < 240) {
            if (idx + 2 > slen) { STEP_LEN = 1; STEP_W = 1; return }
            STEP_LEN = 3
            b2 = ord[substr(s, idx + 1, 1)] + 0
            b3 = ord[substr(s, idx + 2, 1)] + 0
            if ((b1 == 226 && b2 == 128 && b3 >= 139 && b3 <= 143) ||
                (b1 == 239 && b2 == 184 && b3 <= 143) ||
                (b1 == 239 && b2 == 187 && b3 == 191)) { STEP_W = 0; return }
            if ((b1 == 225 && (b2 == 132 || (b2 == 133 && b3 <= 159))) ||
                (b1 == 226 && b2 >= 186) ||
                (b1 >= 227 && b1 <= 233) ||
                (b1 == 234 && (b2 <= 147 || b2 >= 176)) ||
                (b1 >= 235 && b1 <= 236) ||
                (b1 == 237 && b2 <= 158) ||
                (b1 == 239 && ((b2 >= 164 && b2 <= 171) ||
                               (b2 == 184 && b3 >= 144) ||
                               (b2 == 185 && b3 <= 175) ||
                               (b2 == 188 && b3 >= 129) ||
                               (b2 == 189 && b3 <= 160) ||
                               (b2 == 191 && b3 >= 160 && b3 <= 166)))) {
                STEP_W = 2; return
            }
            STEP_W = 1; return
        }
        if (b1 >= 240) {
            STEP_LEN = (idx + 3 <= slen ? 4 : 1)
            STEP_W = 2; return
        }
        STEP_LEN = 1; STEP_W = 1
    }
    {
        s = $0
        gsub(/\r$/, "", s)
        slen = length(s)
        n = 0
        idx = 1
        while (idx <= slen) {
            char_step(s, idx, slen)
            n++
            ch[n] = substr(s, idx, STEP_LEN)
            w[n] = STEP_W
            idx += STEP_LEN
        }
        if (n == 0) { print ""; next }

        pos = 1
        while (pos <= n) {
            cur_w = 0
            end_i = pos - 1
            last_sp = 0
            last_open = 0
            last_brk = 0
            for (k = pos; k <= n; k++) {
                if (cur_w + w[k] > MAX_W) break
                cur_w += w[k]
                end_i = k
                if (ch[k] == " ") last_sp = k
                else if (ch[k] == "(" || ch[k] == "[" || ch[k] == "（") last_open = k
                else if (ch[k] == "," || ch[k] == "/" || ch[k] == "-" || ch[k] == ":" || ch[k] == "·" || ch[k] == "，" || ch[k] == "、") last_brk = k
            }
            if (end_i < pos) end_i = pos
            if (end_i < n) {
                if (last_sp > pos) {
                    cut = last_sp - 1
                    next_pos = last_sp + 1
                } else if (last_open > pos && (last_open - pos) >= 6) {
                    cut = last_open - 1
                    next_pos = last_open
                } else if (last_brk >= pos && (last_brk - pos) >= 6) {
                    cut = last_brk
                    next_pos = last_brk + 1
                } else {
                    cut = end_i
                    next_pos = end_i + 1
                }
            } else {
                cut = end_i
                next_pos = n + 1
            }
            out = ""
            for (k = pos; k <= cut; k++) out = out ch[k]
            sub(/[[:space:]]+$/, "", out)
            print out
            pos = next_pos
            while (pos <= n && ch[pos] == " ") pos++
        }
    }' <<<"$text"
}

print_section_header() {
    local title="$1"
    local tw rule_w i rule=""
    tw=$(display_width "$title")
    rule_w=$((72 - tw - 1))
    ((rule_w < 2)) && rule_w=2
    for ((i = 0; i < rule_w; i++)); do
        rule+="─"
    done
    printf "${Font_White}${Font_B}%s${Font_Suffix} ${Font_D}%s${Font_Suffix}\n" "$title" "$rule"
}

print_s1_wrapped() {
    local label="$1" text="$2" color="$3" cont_ind="${4:-}" hl_arrow="${5:-0}"
    [[ -z "$text" ]] && return 0
    local pad_w=16
    [[ "$LANG_CODE" == "en" ]] && pad_w=20
    local max_w=$((72 - pad_w))
    local lead_ind=""
    if [[ "$text" =~ ^([[:space:]]+)(.*)$ ]]; then
        lead_ind="${BASH_REMATCH[1]}"
        text="${BASH_REMATCH[2]}"
        [[ -z "$cont_ind" ]] && cont_ind="$lead_ind"
    fi
    local lead_w=${#lead_ind}
    local cont_w=${#cont_ind}
    local max_ind_w=$((lead_w > cont_w ? lead_w : cont_w))
    local eff_w=$((max_w - max_ind_w))
    ((eff_w < 16)) && eff_w=16
    local arrow_ansi="${Font_Yellow}${Font_B}->${Font_Suffix}${color}"
    local first=1 line out_line
    while IFS= read -r line; do
        if [[ $first -eq 1 ]]; then
            if [[ -n "$label" ]]; then
                printf "${Font_Cyan}%s${Font_Suffix}" "$label"
            else
                printf "%*s" "$pad_w" ""
            fi
            out_line="${lead_ind}${line}"
            first=0
        else
            printf "%*s" "$pad_w" ""
            out_line="${cont_ind}${line}"
        fi
        if [[ "$hl_arrow" == "1" && "$out_line" == *"->"* ]]; then
            local rest="$out_line" seg
            printf "%b" "$color"
            while [[ "$rest" == *"->"* ]]; do
                seg="${rest%%->*}"
                printf "%s%b" "$seg" "$arrow_ansi"
                rest="${rest#*->}"
            done
            printf "%s%b\n" "$rest" "$Font_Suffix"
        else
            printf "%b%s%b\n" "$color" "$out_line" "$Font_Suffix"
        fi
    done < <(wrap_text_cols "$eff_w" "$text")
}

# Convert decimal lat/lon to DMS using awk (no bc needed)
generate_dms() {
    local lat="$1" lon="$2"
    if [[ -z "$lat" || "$lat" == "null" || -z "$lon" || "$lon" == "null" ]]; then
        echo ""
        return
    fi
    awk -v lat="$lat" -v lon="$lon" '
    function to_dms(v, pos, neg,   dir, d, m_full, m, s) {
        if (v == "" || v !~ /^-?[0-9]+(\.[0-9]+)?$/) return ""
        dir = (v < 0) ? neg : pos
        if (v < 0) v = -v
        d = int(v)
        m_full = (v - d) * 60
        m = int(m_full)
        s = int((m_full - m) * 60 + 0.5)
        if (s >= 60) { s -= 60; m += 1 }
        if (m >= 60) { m -= 60; d += 1 }
        return sprintf("%d°%d′%d″%s", d, m, s, dir)
    }
    BEGIN {
        lo = to_dms(lon, "E", "W")
        la = to_dms(lat, "N", "S")
        if (lo != "" && la != "") printf "%s, %s", lo, la
    }'
}

# ----------------------------- Country Lookup Tables --------------------------
_match_country_iso2_token() {
    local raw="$1"
    raw=$(printf '%s' "$raw" | sed -E "s/’/'/g; s/^[[:space:]]+//; s/[[:space:]]+$//")
    local key="${raw,,}"
    case "$key" in
        "usa"|"united states"|"united states of america"|"u.s."|"u.s.a."|"us") echo "US" ;;
        "uk"|"united kingdom"|"great britain"|"england"|"scotland"|"wales"|"northern ireland") echo "GB" ;;
        "japan") echo "JP" ;;
        "china"|"people's republic of china"|"prc"|"mainland china") echo "CN" ;;
        "hong kong"|"hong kong sar"|"hong kong sar china") echo "HK" ;;
        "macao"|"macau"|"macao sar"|"macau sar"|"macao sar china") echo "MO" ;;
        "taiwan"|"chinese taipei") echo "TW" ;;
        "singapore") echo "SG" ;;
        "south korea"|"republic of korea"|"korea") echo "KR" ;;
        "north korea"|"democratic people's republic of korea"|"dprk") echo "KP" ;;
        "germany") echo "DE" ;;
        "france") echo "FR" ;;
        "netherlands"|"the netherlands"|"holland") echo "NL" ;;
        "canada") echo "CA" ;;
        "australia") echo "AU" ;;
        "new zealand") echo "NZ" ;;
        "india") echo "IN" ;;
        "russia"|"russian federation") echo "RU" ;;
        "belarus") echo "BY" ;;
        "ukraine") echo "UA" ;;
        "italy") echo "IT" ;;
        "spain") echo "ES" ;;
        "switzerland") echo "CH" ;;
        "austria") echo "AT" ;;
        "sweden") echo "SE" ;;
        "norway") echo "NO" ;;
        "finland") echo "FI" ;;
        "denmark") echo "DK" ;;
        "ireland") echo "IE" ;;
        "belgium") echo "BE" ;;
        "luxembourg") echo "LU" ;;
        "portugal") echo "PT" ;;
        "poland") echo "PL" ;;
        "czechia"|"czech republic") echo "CZ" ;;
        "romania") echo "RO" ;;
        "hungary") echo "HU" ;;
        "bulgaria") echo "BG" ;;
        "greece") echo "GR" ;;
        "turkey"|"türkiye"|"turkiye") echo "TR" ;;
        "israel") echo "IL" ;;
        "uae"|"united arab emirates") echo "AE" ;;
        "saudi arabia") echo "SA" ;;
        "iran") echo "IR" ;;
        "iraq") echo "IQ" ;;
        "syria") echo "SY" ;;
        "cuba") echo "CU" ;;
        "qatar") echo "QA" ;;
        "kuwait") echo "KW" ;;
        "bahrain") echo "BH" ;;
        "oman") echo "OM" ;;
        "jordan") echo "JO" ;;
        "lebanon") echo "LB" ;;
        "yemen") echo "YE" ;;
        "palestine"|"palestinian territories") echo "PS" ;;
        "afghanistan") echo "AF" ;;
        "thailand") echo "TH" ;;
        "vietnam"|"viet nam") echo "VN" ;;
        "malaysia") echo "MY" ;;
        "indonesia") echo "ID" ;;
        "philippines"|"the philippines") echo "PH" ;;
        "cambodia") echo "KH" ;;
        "myanmar"|"burma"|"myanmar (burma)") echo "MM" ;;
        "laos") echo "LA" ;;
        "brunei") echo "BN" ;;
        "timor-leste"|"east timor") echo "TL" ;;
        "bangladesh") echo "BD" ;;
        "pakistan") echo "PK" ;;
        "sri lanka") echo "LK" ;;
        "nepal") echo "NP" ;;
        "bhutan") echo "BT" ;;
        "maldives") echo "MV" ;;
        "kazakhstan") echo "KZ" ;;
        "uzbekistan") echo "UZ" ;;
        "kyrgyzstan") echo "KG" ;;
        "tajikistan") echo "TJ" ;;
        "turkmenistan") echo "TM" ;;
        "mongolia") echo "MN" ;;
        "brazil") echo "BR" ;;
        "argentina") echo "AR" ;;
        "chile") echo "CL" ;;
        "mexico") echo "MX" ;;
        "colombia") echo "CO" ;;
        "peru") echo "PE" ;;
        "venezuela") echo "VE" ;;
        "uruguay") echo "UY" ;;
        "paraguay") echo "PY" ;;
        "bolivia") echo "BO" ;;
        "ecuador") echo "EC" ;;
        "costa rica") echo "CR" ;;
        "panama") echo "PA" ;;
        "dominican republic") echo "DO" ;;
        "puerto rico") echo "PR" ;;
        "guatemala") echo "GT" ;;
        "el salvador") echo "SV" ;;
        "honduras") echo "HN" ;;
        "nicaragua") echo "NI" ;;
        "jamaica") echo "JM" ;;
        "bahamas"|"the bahamas") echo "BS" ;;
        "barbados") echo "BB" ;;
        "trinidad and tobago"|"trinidad & tobago") echo "TT" ;;
        "cayman islands") echo "KY" ;;
        "bermuda") echo "BM" ;;
        "curaçao"|"curacao") echo "CW" ;;
        "aruba") echo "AW" ;;
        "u.s. virgin islands") echo "VI" ;;
        "british virgin islands") echo "VG" ;;
        "south africa") echo "ZA" ;;
        "egypt") echo "EG" ;;
        "nigeria") echo "NG" ;;
        "kenya") echo "KE" ;;
        "morocco") echo "MA" ;;
        "tunisia") echo "TN" ;;
        "algeria") echo "DZ" ;;
        "libya") echo "LY" ;;
        "sudan") echo "SD" ;;
        "south sudan") echo "SS" ;;
        "ethiopia") echo "ET" ;;
        "tanzania") echo "TZ" ;;
        "uganda") echo "UG" ;;
        "ghana") echo "GH" ;;
        "senegal") echo "SN" ;;
        "côte d'ivoire"|"cote d'ivoire"|"ivory coast") echo "CI" ;;
        "cameroon") echo "CM" ;;
        "angola") echo "AO" ;;
        "mozambique") echo "MZ" ;;
        "zambia") echo "ZM" ;;
        "zimbabwe") echo "ZW" ;;
        "botswana") echo "BW" ;;
        "namibia") echo "NA" ;;
        "mauritius") echo "MU" ;;
        "madagascar") echo "MG" ;;
        "rwanda") echo "RW" ;;
        "congo - kinshasa"|"democratic republic of the congo"|"dr congo"|"drc") echo "CD" ;;
        "congo - brazzaville"|"republic of the congo") echo "CG" ;;
        "somalia") echo "SO" ;;
        "mali") echo "ML" ;;
        "seychelles") echo "SC" ;;
        "réunion"|"reunion") echo "RE" ;;
        "iceland") echo "IS" ;;
        "estonia") echo "EE" ;;
        "latvia") echo "LV" ;;
        "lithuania") echo "LT" ;;
        "slovakia") echo "SK" ;;
        "slovenia") echo "SI" ;;
        "croatia") echo "HR" ;;
        "serbia") echo "RS" ;;
        "bosnia and herzegovina"|"bosnia & herzegovina") echo "BA" ;;
        "montenegro") echo "ME" ;;
        "north macedonia"|"macedonia") echo "MK" ;;
        "albania") echo "AL" ;;
        "kosovo") echo "XK" ;;
        "moldova") echo "MD" ;;
        "georgia") echo "GE" ;;
        "armenia") echo "AM" ;;
        "azerbaijan") echo "AZ" ;;
        "cyprus") echo "CY" ;;
        "malta") echo "MT" ;;
        "monaco") echo "MC" ;;
        "liechtenstein") echo "LI" ;;
        "andorra") echo "AD" ;;
        "san marino") echo "SM" ;;
        "vatican city") echo "VA" ;;
        "gibraltar") echo "GI" ;;
        "isle of man") echo "IM" ;;
        "jersey") echo "JE" ;;
        "guernsey") echo "GG" ;;
        "faroe islands") echo "FO" ;;
        "greenland") echo "GL" ;;
        "åland islands"|"aland islands") echo "AX" ;;
        "guam") echo "GU" ;;
        "northern mariana islands") echo "MP" ;;
        "fiji") echo "FJ" ;;
        "papua new guinea") echo "PG" ;;
        "new caledonia") echo "NC" ;;
        "french polynesia") echo "PF" ;;
        "samoa") echo "WS" ;;
        "tonga") echo "TO" ;;
        "vanuatu") echo "VU" ;;
        "antarctica") echo "AQ" ;;
        *)
            if [[ ${#raw} -eq 2 && "$raw" =~ ^[A-Za-z]{2}$ ]]; then
                echo "${raw^^}"
            else
                echo ""
            fi
            ;;
    esac
}

# Location string to ISO 3166-1 Alpha-2
country_name_to_iso2() {
    local full="$1" cand res="" stripped
    [[ -z "$full" ]] && { echo ""; return; }
    cand="${full##*, }"
    res=$(_match_country_iso2_token "$cand")
    if [[ -z "$res" && "$cand" == *" - "* ]]; then
        res=$(_match_country_iso2_token "${cand##* - }")
    fi
    if [[ -z "$res" ]]; then
        stripped=$(printf '%s' "$cand" | sed -E 's/^[0-9-]+[[:space:]]+//; s/[[:space:]]+[0-9-]+$//')
        [[ "$stripped" != "$cand" ]] && res=$(_match_country_iso2_token "$stripped")
    fi
    if [[ -z "$res" && "$stripped" == *" - "* ]]; then
        res=$(_match_country_iso2_token "${stripped##* - }")
    fi
    echo "$res"
}

# ISO 3166-1 Alpha-3 to Alpha-2
iso3_to_iso2() {
    case "${1^^}" in
        ABW) echo "AW" ;; AFG) echo "AF" ;; AGO) echo "AO" ;; AIA) echo "AI" ;; ALA) echo "AX" ;;
        ALB) echo "AL" ;; AND) echo "AD" ;; ARE) echo "AE" ;; ARG) echo "AR" ;; ARM) echo "AM" ;;
        ASM) echo "AS" ;; ATA) echo "AQ" ;; ATF) echo "TF" ;; ATG) echo "AG" ;; AUS) echo "AU" ;;
        AUT) echo "AT" ;; AZE) echo "AZ" ;; BDI) echo "BI" ;; BEL) echo "BE" ;; BEN) echo "BJ" ;;
        BES) echo "BQ" ;; BFA) echo "BF" ;; BGD) echo "BD" ;; BGR) echo "BG" ;; BHR) echo "BH" ;;
        BHS) echo "BS" ;; BIH) echo "BA" ;; BLM) echo "BL" ;; BLR) echo "BY" ;; BLZ) echo "BZ" ;;
        BMU) echo "BM" ;; BOL) echo "BO" ;; BRA) echo "BR" ;; BRB) echo "BB" ;; BRN) echo "BN" ;;
        BTN) echo "BT" ;; BVT) echo "BV" ;; BWA) echo "BW" ;; CAF) echo "CF" ;; CAN) echo "CA" ;;
        CCK) echo "CC" ;; CHE) echo "CH" ;; CHL) echo "CL" ;; CHN) echo "CN" ;; CIV) echo "CI" ;;
        CMR) echo "CM" ;; COD) echo "CD" ;; COG) echo "CG" ;; COK) echo "CK" ;; COL) echo "CO" ;;
        COM) echo "KM" ;; CPV) echo "CV" ;; CRI) echo "CR" ;; CUB) echo "CU" ;; CUW) echo "CW" ;;
        CXR) echo "CX" ;; CYM) echo "KY" ;; CYP) echo "CY" ;; CZE) echo "CZ" ;; DEU) echo "DE" ;;
        DJI) echo "DJ" ;; DMA) echo "DM" ;; DNK) echo "DK" ;; DOM) echo "DO" ;; DZA) echo "DZ" ;;
        ECU) echo "EC" ;; EGY) echo "EG" ;; ERI) echo "ER" ;; ESH) echo "EH" ;; ESP) echo "ES" ;;
        EST) echo "EE" ;; ETH) echo "ET" ;; FIN) echo "FI" ;; FJI) echo "FJ" ;; FLK) echo "FK" ;;
        FRA) echo "FR" ;; FRO) echo "FO" ;; FSM) echo "FM" ;; GAB) echo "GA" ;; GBR) echo "GB" ;;
        GEO) echo "GE" ;; GGY) echo "GG" ;; GHA) echo "GH" ;; GIB) echo "GI" ;; GIN) echo "GN" ;;
        GLP) echo "GP" ;; GMB) echo "GM" ;; GNB) echo "GW" ;; GNQ) echo "GQ" ;; GRC) echo "GR" ;;
        GRD) echo "GD" ;; GRL) echo "GL" ;; GTM) echo "GT" ;; GUF) echo "GF" ;; GUM) echo "GU" ;;
        GUY) echo "GY" ;; HKG) echo "HK" ;; HMD) echo "HM" ;; HND) echo "HN" ;; HRV) echo "HR" ;;
        HTI) echo "HT" ;; HUN) echo "HU" ;; IDN) echo "ID" ;; IMN) echo "IM" ;; IND) echo "IN" ;;
        IOT) echo "IO" ;; IRL) echo "IE" ;; IRN) echo "IR" ;; IRQ) echo "IQ" ;; ISL) echo "IS" ;;
        ISR) echo "IL" ;; ITA) echo "IT" ;; JAM) echo "JM" ;; JEY) echo "JE" ;; JOR) echo "JO" ;;
        JPN) echo "JP" ;; KAZ) echo "KZ" ;; KEN) echo "KE" ;; KGZ) echo "KG" ;; KHM) echo "KH" ;;
        KIR) echo "KI" ;; KNA) echo "KN" ;; KOR) echo "KR" ;; KWT) echo "KW" ;; LAO) echo "LA" ;;
        LBN) echo "LB" ;; LBR) echo "LR" ;; LBY) echo "LY" ;; LCA) echo "LC" ;; LIE) echo "LI" ;;
        LKA) echo "LK" ;; LSO) echo "LS" ;; LTU) echo "LT" ;; LUX) echo "LU" ;; LVA) echo "LV" ;;
        MAC) echo "MO" ;; MAF) echo "MF" ;; MAR) echo "MA" ;; MCO) echo "MC" ;; MDA) echo "MD" ;;
        MDG) echo "MG" ;; MDV) echo "MV" ;; MEX) echo "MX" ;; MHL) echo "MH" ;; MKD) echo "MK" ;;
        MLI) echo "ML" ;; MLT) echo "MT" ;; MMR) echo "MM" ;; MNE) echo "ME" ;; MNG) echo "MN" ;;
        MNP) echo "MP" ;; MOZ) echo "MZ" ;; MRT) echo "MR" ;; MSR) echo "MS" ;; MTQ) echo "MQ" ;;
        MUS) echo "MU" ;; MWI) echo "MW" ;; MYS) echo "MY" ;; MYT) echo "YT" ;; NAM) echo "NA" ;;
        NCL) echo "NC" ;; NER) echo "NE" ;; NFK) echo "NF" ;; NGA) echo "NG" ;; NIC) echo "NI" ;;
        NIU) echo "NU" ;; NLD) echo "NL" ;; NOR) echo "NO" ;; NPL) echo "NP" ;; NRU) echo "NR" ;;
        NZL) echo "NZ" ;; OMN) echo "OM" ;; PAK) echo "PK" ;; PAN) echo "PA" ;; PCN) echo "PN" ;;
        PER) echo "PE" ;; PHL) echo "PH" ;; PLW) echo "PW" ;; PNG) echo "PG" ;; POL) echo "PL" ;;
        PRI) echo "PR" ;; PRK) echo "KP" ;; PRT) echo "PT" ;; PRY) echo "PY" ;; PSE) echo "PS" ;;
        PYF) echo "PF" ;; QAT) echo "QA" ;; REU) echo "RE" ;; ROU) echo "RO" ;; RUS) echo "RU" ;;
        RWA) echo "RW" ;; SAU) echo "SA" ;; SDN) echo "SD" ;; SEN) echo "SN" ;; SGP) echo "SG" ;;
        SGS) echo "GS" ;; SHN) echo "SH" ;; SJM) echo "SJ" ;; SLB) echo "SB" ;; SLE) echo "SL" ;;
        SLV) echo "SV" ;; SMR) echo "SM" ;; SOM) echo "SO" ;; SPM) echo "PM" ;; SRB) echo "RS" ;;
        SSD) echo "SS" ;; STP) echo "ST" ;; SUR) echo "SR" ;; SVK) echo "SK" ;; SVN) echo "SI" ;;
        SWE) echo "SE" ;; SWZ) echo "SZ" ;; SXM) echo "SX" ;; SYC) echo "SC" ;; SYR) echo "SY" ;;
        TCA) echo "TC" ;; TCD) echo "TD" ;; TGO) echo "TG" ;; THA) echo "TH" ;; TJK) echo "TJ" ;;
        TKL) echo "TK" ;; TKM) echo "TM" ;; TLS) echo "TL" ;; TON) echo "TO" ;; TTO) echo "TT" ;;
        TUN) echo "TN" ;; TUR) echo "TR" ;; TUV) echo "TV" ;; TWN) echo "TW" ;; TZA) echo "TZ" ;;
        UGA) echo "UG" ;; UKR) echo "UA" ;; UMI) echo "UM" ;; URY) echo "UY" ;; USA) echo "US" ;;
        UZB) echo "UZ" ;; VAT) echo "VA" ;; VCT) echo "VC" ;; VEN) echo "VE" ;; VGB) echo "VG" ;;
        VIR) echo "VI" ;; VNM) echo "VN" ;; VUT) echo "VU" ;; WLF) echo "WF" ;; WSM) echo "WS" ;;
        XKX) echo "XK" ;; YEM) echo "YE" ;; ZAF) echo "ZA" ;; ZMB) echo "ZM" ;; ZWE) echo "ZW" ;;
        *) echo "" ;;
    esac
}

iso2_to_display_name() {
    local cc="${1^^}"
    if [[ "$LANG_CODE" == "en" ]]; then
        case "$cc" in
            US) echo "United States" ;; GB) echo "United Kingdom" ;; JP) echo "Japan" ;;
            CN) echo "China" ;; HK) echo "Hong Kong" ;; MO) echo "Macau" ;; TW) echo "Taiwan" ;;
            SG) echo "Singapore" ;; KR) echo "South Korea" ;; KP) echo "North Korea" ;;
            DE) echo "Germany" ;; FR) echo "France" ;; NL) echo "Netherlands" ;; CA) echo "Canada" ;;
            AU) echo "Australia" ;; NZ) echo "New Zealand" ;; IN) echo "India" ;;
            RU) echo "Russia" ;; BY) echo "Belarus" ;; UA) echo "Ukraine" ;;
            IT) echo "Italy" ;; ES) echo "Spain" ;; CH) echo "Switzerland" ;; AT) echo "Austria" ;;
            SE) echo "Sweden" ;; NO) echo "Norway" ;; FI) echo "Finland" ;; DK) echo "Denmark" ;;
            IE) echo "Ireland" ;; BE) echo "Belgium" ;; PL) echo "Poland" ;; LU) echo "Luxembourg" ;;
            PT) echo "Portugal" ;; CZ) echo "Czechia" ;; RO) echo "Romania" ;; HU) echo "Hungary" ;;
            BG) echo "Bulgaria" ;; GR) echo "Greece" ;; SK) echo "Slovakia" ;; SI) echo "Slovenia" ;;
            HR) echo "Croatia" ;; RS) echo "Serbia" ;; BA) echo "Bosnia & Herzegovina" ;;
            ME) echo "Montenegro" ;; MK) echo "North Macedonia" ;; AL) echo "Albania" ;; XK) echo "Kosovo" ;;
            EE) echo "Estonia" ;; LV) echo "Latvia" ;; LT) echo "Lithuania" ;; IS) echo "Iceland" ;;
            CY) echo "Cyprus" ;; MT) echo "Malta" ;; MC) echo "Monaco" ;; LI) echo "Liechtenstein" ;;
            AD) echo "Andorra" ;; SM) echo "San Marino" ;; VA) echo "Vatican City" ;;
            GI) echo "Gibraltar" ;; IM) echo "Isle of Man" ;; JE) echo "Jersey" ;; GG) echo "Guernsey" ;;
            FO) echo "Faroe Islands" ;; GL) echo "Greenland" ;; AX) echo "Aland Islands" ;;
            MD) echo "Moldova" ;; GE) echo "Georgia" ;; AM) echo "Armenia" ;; AZ) echo "Azerbaijan" ;;
            KZ) echo "Kazakhstan" ;; UZ) echo "Uzbekistan" ;; KG) echo "Kyrgyzstan" ;;
            TJ) echo "Tajikistan" ;; TM) echo "Turkmenistan" ;; MN) echo "Mongolia" ;;
            TR) echo "Turkey" ;; IL) echo "Israel" ;; AE) echo "UAE" ;; SA) echo "Saudi Arabia" ;;
            QA) echo "Qatar" ;; KW) echo "Kuwait" ;; BH) echo "Bahrain" ;; OM) echo "Oman" ;;
            JO) echo "Jordan" ;; LB) echo "Lebanon" ;; IQ) echo "Iraq" ;; YE) echo "Yemen" ;;
            PS) echo "Palestine" ;; AF) echo "Afghanistan" ;;
            IR) echo "Iran" ;; SY) echo "Syria" ;; CU) echo "Cuba" ;;
            TH) echo "Thailand" ;; VN) echo "Vietnam" ;; MY) echo "Malaysia" ;; ID) echo "Indonesia" ;;
            PH) echo "Philippines" ;; KH) echo "Cambodia" ;; MM) echo "Myanmar" ;; LA) echo "Laos" ;;
            BN) echo "Brunei" ;; TL) echo "Timor-Leste" ;;
            PK) echo "Pakistan" ;; BD) echo "Bangladesh" ;; LK) echo "Sri Lanka" ;; NP) echo "Nepal" ;;
            BT) echo "Bhutan" ;; MV) echo "Maldives" ;;
            BR) echo "Brazil" ;; AR) echo "Argentina" ;; MX) echo "Mexico" ;;
            CO) echo "Colombia" ;; CL) echo "Chile" ;; PE) echo "Peru" ;;
            VE) echo "Venezuela" ;; UY) echo "Uruguay" ;; PY) echo "Paraguay" ;;
            BO) echo "Bolivia" ;; EC) echo "Ecuador" ;; CR) echo "Costa Rica" ;; PA) echo "Panama" ;;
            DO) echo "Dominican Republic" ;; PR) echo "Puerto Rico" ;; GT) echo "Guatemala" ;;
            SV) echo "El Salvador" ;; HN) echo "Honduras" ;; NI) echo "Nicaragua" ;;
            JM) echo "Jamaica" ;; BS) echo "Bahamas" ;; BB) echo "Barbados" ;; TT) echo "Trinidad & Tobago" ;;
            KY) echo "Cayman Islands" ;; BM) echo "Bermuda" ;; CW) echo "Curacao" ;; AW) echo "Aruba" ;;
            VI) echo "U.S. Virgin Islands" ;; VG) echo "British Virgin Islands" ;;
            GU) echo "Guam" ;; MP) echo "Northern Mariana Islands" ;; FJ) echo "Fiji" ;;
            PG) echo "Papua New Guinea" ;; NC) echo "New Caledonia" ;; PF) echo "French Polynesia" ;;
            WS) echo "Samoa" ;; TO) echo "Tonga" ;; VU) echo "Vanuatu" ;;
            ZA) echo "South Africa" ;; EG) echo "Egypt" ;; NG) echo "Nigeria" ;;
            KE) echo "Kenya" ;; MA) echo "Morocco" ;; TN) echo "Tunisia" ;; DZ) echo "Algeria" ;;
            LY) echo "Libya" ;; SD) echo "Sudan" ;; SS) echo "South Sudan" ;; ET) echo "Ethiopia" ;;
            TZ) echo "Tanzania" ;; UG) echo "Uganda" ;; GH) echo "Ghana" ;; SN) echo "Senegal" ;;
            CI) echo "Cote d'Ivoire" ;; CM) echo "Cameroon" ;; AO) echo "Angola" ;; MZ) echo "Mozambique" ;;
            ZM) echo "Zambia" ;; ZW) echo "Zimbabwe" ;; BW) echo "Botswana" ;; NA) echo "Namibia" ;;
            MU) echo "Mauritius" ;; MG) echo "Madagascar" ;; RW) echo "Rwanda" ;;
            CD) echo "DR Congo" ;; CG) echo "Republic of the Congo" ;;
            SO) echo "Somalia" ;; ML) echo "Mali" ;; SC) echo "Seychelles" ;; RE) echo "Reunion" ;;
            AQ) echo "Antarctica" ;; EU) echo "European Union" ;;
            *) echo "$cc" ;;
        esac
    else
        case "$cc" in
            US) echo "美国" ;; GB) echo "英国" ;; JP) echo "日本" ;;
            CN) echo "中国" ;; HK) echo "中国香港" ;; MO) echo "中国澳门" ;; TW) echo "中国台湾" ;;
            SG) echo "新加坡" ;; KR) echo "韩国" ;; KP) echo "朝鲜" ;;
            DE) echo "德国" ;; FR) echo "法国" ;; NL) echo "荷兰" ;; CA) echo "加拿大" ;;
            AU) echo "澳大利亚" ;; NZ) echo "新西兰" ;; IN) echo "印度" ;;
            RU) echo "俄罗斯" ;; BY) echo "白俄罗斯" ;; UA) echo "乌克兰" ;;
            IT) echo "意大利" ;; ES) echo "西班牙" ;; CH) echo "瑞士" ;; AT) echo "奥地利" ;;
            SE) echo "瑞典" ;; NO) echo "挪威" ;; FI) echo "芬兰" ;; DK) echo "丹麦" ;;
            IE) echo "爱尔兰" ;; BE) echo "比利时" ;; PL) echo "波兰" ;; LU) echo "卢森堡" ;;
            PT) echo "葡萄牙" ;; CZ) echo "捷克" ;; RO) echo "罗马尼亚" ;; HU) echo "匈牙利" ;;
            BG) echo "保加利亚" ;; GR) echo "希腊" ;; SK) echo "斯洛伐克" ;; SI) echo "斯洛文尼亚" ;;
            HR) echo "克罗地亚" ;; RS) echo "塞尔维亚" ;; BA) echo "波黑" ;;
            ME) echo "黑山" ;; MK) echo "北马其顿" ;; AL) echo "阿尔巴尼亚" ;; XK) echo "科索沃" ;;
            EE) echo "爱沙尼亚" ;; LV) echo "拉脱维亚" ;; LT) echo "立陶宛" ;; IS) echo "冰岛" ;;
            CY) echo "塞浦路斯" ;; MT) echo "马耳他" ;; MC) echo "摩纳哥" ;; LI) echo "列支敦士登" ;;
            AD) echo "安道尔" ;; SM) echo "圣马力诺" ;; VA) echo "梵蒂冈" ;;
            GI) echo "直布罗陀" ;; IM) echo "马恩岛" ;; JE) echo "泽西岛" ;; GG) echo "根西岛" ;;
            FO) echo "法罗群岛" ;; GL) echo "格陵兰" ;; AX) echo "奥兰群岛" ;;
            MD) echo "摩尔多瓦" ;; GE) echo "格鲁吉亚" ;; AM) echo "亚美尼亚" ;; AZ) echo "阿塞拜疆" ;;
            KZ) echo "哈萨克斯坦" ;; UZ) echo "乌兹别克斯坦" ;; KG) echo "吉尔吉斯斯坦" ;;
            TJ) echo "塔吉克斯坦" ;; TM) echo "土库曼斯坦" ;; MN) echo "蒙古" ;;
            TR) echo "土耳其" ;; IL) echo "以色列" ;; AE) echo "阿联酋" ;; SA) echo "沙特阿拉伯" ;;
            QA) echo "卡塔尔" ;; KW) echo "科威特" ;; BH) echo "巴林" ;; OM) echo "阿曼" ;;
            JO) echo "约旦" ;; LB) echo "黎巴嫩" ;; IQ) echo "伊拉克" ;; YE) echo "也门" ;;
            PS) echo "巴勒斯坦" ;; AF) echo "阿富汗" ;;
            IR) echo "伊朗" ;; SY) echo "叙利亚" ;; CU) echo "古巴" ;;
            TH) echo "泰国" ;; VN) echo "越南" ;; MY) echo "马来西亚" ;; ID) echo "印度尼西亚" ;;
            PH) echo "菲律宾" ;; KH) echo "柬埔寨" ;; MM) echo "缅甸" ;; LA) echo "老挝" ;;
            BN) echo "文莱" ;; TL) echo "东帝汶" ;;
            PK) echo "巴基斯坦" ;; BD) echo "孟加拉国" ;; LK) echo "斯里兰卡" ;; NP) echo "尼泊尔" ;;
            BT) echo "不丹" ;; MV) echo "马尔代夫" ;;
            BR) echo "巴西" ;; AR) echo "阿根廷" ;; MX) echo "墨西哥" ;;
            CO) echo "哥伦比亚" ;; CL) echo "智利" ;; PE) echo "秘鲁" ;;
            VE) echo "委内瑞拉" ;; UY) echo "乌拉圭" ;; PY) echo "巴拉圭" ;;
            BO) echo "玻利维亚" ;; EC) echo "厄瓜多尔" ;; CR) echo "哥斯达黎加" ;; PA) echo "巴拿马" ;;
            DO) echo "多米尼加" ;; PR) echo "波多黎各" ;; GT) echo "危地马拉" ;;
            SV) echo "萨尔瓦多" ;; HN) echo "洪都拉斯" ;; NI) echo "尼加拉瓜" ;;
            JM) echo "牙买加" ;; BS) echo "巴哈马" ;; BB) echo "巴巴多斯" ;; TT) echo "特立尼达和多巴哥" ;;
            KY) echo "开曼群岛" ;; BM) echo "百慕大" ;; CW) echo "库拉索" ;; AW) echo "阿鲁巴" ;;
            VI) echo "美属维尔京群岛" ;; VG) echo "英属维尔京群岛" ;;
            GU) echo "关岛" ;; MP) echo "北马里亚纳群岛" ;; FJ) echo "斐济" ;;
            PG) echo "巴布亚新几内亚" ;; NC) echo "新喀里多尼亚" ;; PF) echo "法属波利尼西亚" ;;
            WS) echo "萨摩亚" ;; TO) echo "汤加" ;; VU) echo "瓦努阿图" ;;
            ZA) echo "南非" ;; EG) echo "埃及" ;; NG) echo "尼日利亚" ;;
            KE) echo "肯尼亚" ;; MA) echo "摩洛哥" ;; TN) echo "突尼斯" ;; DZ) echo "阿尔及利亚" ;;
            LY) echo "利比亚" ;; SD) echo "苏丹" ;; SS) echo "南苏丹" ;; ET) echo "埃塞俄比亚" ;;
            TZ) echo "坦桑尼亚" ;; UG) echo "乌干达" ;; GH) echo "加纳" ;; SN) echo "塞内加尔" ;;
            CI) echo "科特迪瓦" ;; CM) echo "喀麦隆" ;; AO) echo "安哥拉" ;; MZ) echo "莫桑比克" ;;
            ZM) echo "赞比亚" ;; ZW) echo "津巴布韦" ;; BW) echo "博茨瓦纳" ;; NA) echo "纳米比亚" ;;
            MU) echo "毛里求斯" ;; MG) echo "马达加斯加" ;; RW) echo "卢旺达" ;;
            CD) echo "刚果(金)" ;; CG) echo "刚果(布)" ;;
            SO) echo "索马里" ;; ML) echo "马里" ;; SC) echo "塞舌尔" ;; RE) echo "留尼汪" ;;
            AQ) echo "南极洲" ;; EU) echo "欧盟" ;;
            *) echo "$cc" ;;
        esac
    fi
}

# ----------------------------- Network & Stack Wrapper ------------------------
setup_proxy() {
    local p="$1"
    if [[ -z "$p" || "$p" == -* || "$p" =~ [[:space:]] ]] || ! [[ "$p" =~ ^(https?|socks5h?)://[^[:space:]]+$ ]]; then
        init_lang
        echo -e "${Font_Red}${Font_B}${L[err_param]}${Font_Suffix}" >&2
        exit 1
    fi
    RAW_PROXY="$p"
    if [[ "$p" =~ ^socks5h://(.*)$ ]]; then
        PROXY_IS_SOCKS=1
        PROXY_LOCAL="socks5://${BASH_REMATCH[1]}"
        PROXY_REMOTE="socks5h://${BASH_REMATCH[1]}"
    elif [[ "$p" =~ ^socks5://(.*)$ ]]; then
        PROXY_IS_SOCKS=1
        PROXY_LOCAL="socks5://${BASH_REMATCH[1]}"
        PROXY_REMOTE="socks5h://${BASH_REMATCH[1]}"
    else
        PROXY_IS_SOCKS=0
        PROXY_LOCAL="$p"
        PROXY_REMOTE="$p"
    fi
}

resolve_aaaa() {
    local host="$1" ip=""
    if command -v dig >/dev/null 2>&1; then
        ip=$(dig +short +time=2 +tries=1 AAAA "$host" 2>/dev/null | grep -E '^[0-9a-fA-F:]+$' | grep ':' | head -n 1)
        if [[ -z "$ip" && "$host" == "www.reddit.com" ]]; then
            ip=$(dig +short +time=2 +tries=1 AAAA reddit.com 2>/dev/null | grep -E '^[0-9a-fA-F:]+$' | grep ':' | head -n 1)
            [[ -z "$ip" ]] && ip=$(dig +short +time=2 +tries=1 AAAA dualstack.reddit.map.fastly.net 2>/dev/null | grep -E '^[0-9a-fA-F:]+$' | grep ':' | head -n 1)
        fi
    fi
    if [[ -z "$ip" ]] && command -v getent >/dev/null 2>&1; then
        ip=$(getent ahostsv6 "$host" 2>/dev/null | awk '$1 ~ /:/ && $1 !~ /^::ffff:/ {print $1; exit}')
    fi
    printf '%s' "$ip"
}

curl_q() {
    if [[ -n "$USE_NIC" && -z "$RAW_PROXY" ]]; then
        curl -q -A "$UA_CHROME" --noproxy '*' "$@"
    else
        curl -q -A "$UA_CHROME" "$@"
    fi
}

curl_aux() {
    local out=""
    if [[ -n "$RAW_PROXY" ]]; then
        local -a clean_args=()
        local a
        for a in "$@"; do
            [[ "$a" == "-4" ]] && continue
            clean_args+=("$a")
        done
        local -a px_args=(-x "$PROXY_REMOTE")
        [[ -n "$USE_NIC" ]] && px_args=(--interface "$USE_NIC" "${px_args[@]}")
        out=$(curl -q -A "$UA_CHROME" "${px_args[@]}" "${clean_args[@]}" 2>/dev/null || true)
    elif [[ -n "$USE_NIC" ]]; then
        out=$(curl -q -A "$UA_CHROME" --noproxy '*' --interface "$USE_NIC" "$@" 2>/dev/null || true)
    else
        out=$(curl -q -A "$UA_CHROME" "$@" 2>/dev/null || true)
    fi
    printf '%s' "$out"
}

# Stack-aware curl helper: curl_s <4|6> <url> [extra curl args...]
# Supports true IPv4 and IPv6 testing both directly AND through dual-stack SOCKS5 proxies.
curl_s() {
    local stack="$1"
    local url="$2"
    shift 2

    local -a args=()
    [[ -n "$USE_NIC" ]] && args+=(--interface "$USE_NIC")

    if [[ -z "$RAW_PROXY" ]]; then
        args+=("-$stack")
        curl_q "${args[@]}" "$@" -- "$url"
        return $?
    fi

    if [[ $PROXY_IS_SOCKS -eq 1 ]]; then
        if [[ "$stack" == "4" ]]; then
            # Force local A resolution if proxy host itself is IPv4/hostname
            args+=(-4 -x "$PROXY_LOCAL")
            curl_q "${args[@]}" "$@" -- "$url"
            return $?
        else
            # stack == 6 over SOCKS5: extract host & port, resolve AAAA locally, pass --resolve
            local proto_stripped="${url#*://}"
            local hostport="${proto_stripped%%/*}"
            hostport="${hostport%%\?*}"
            local host="$hostport"
            local port="443"
            [[ "$url" == http://* ]] && port="80"
            if [[ "$hostport" =~ ^\[([^\]]+)\]:([0-9]+)$ ]]; then
                host="${BASH_REMATCH[1]}"
                port="${BASH_REMATCH[2]}"
            elif [[ "$hostport" =~ ^\[([^\]]+)\]$ ]]; then
                host="${BASH_REMATCH[1]}"
            elif [[ "$hostport" == *:* ]]; then
                host="${hostport%%:*}"
                port="${hostport##*:}"
            fi

            if [[ "$host" == *:* ]]; then
                # Already an IPv6 literal
                args+=(-x "$PROXY_REMOTE")
                curl_q "${args[@]}" "$@" -- "$url"
                return $?
            fi

            local aaaa
            aaaa=$(resolve_aaaa "$host")
            if [[ -z "$aaaa" ]]; then
                return 6
            fi
            args+=(-x "$PROXY_LOCAL" --resolve "${host}:${port}:[${aaaa}]")
            curl_q "${args[@]}" "$@" -- "$url"
            return $?
        fi
    else
        # HTTP/HTTPS proxy: egress family controlled by proxy
        args+=(-x "$PROXY_REMOTE")
        curl_q "${args[@]}" "$@" -- "$url"
        return $?
    fi
}

is_valid_ipv4() {
    local ip="$1"
    [[ "$ip" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || return 1
    local IFS='.'
    read -r -a octets <<<"$ip"
    for o in "${octets[@]}"; do
        ((o >= 0 && o <= 255)) || return 1
    done
    return 0
}

is_valid_ipv6() {
    local ip="$1"
    [[ "$ip" == *:* && "$ip" =~ ^[0-9a-fA-F:]+$ ]] || return 1
    return 0
}

detect_egress_ips() {
    IPV4=""
    IPV6=""
    HAS_V4=0
    HAS_V6=0

    if [[ $CHECK_V4 -eq 1 ]]; then
        local -a v4_apis=(
            "https://iplark.com/ipapi/public/ip"
            "https://v4-probe.ipforai.cc/api/ip-profile/echo"
            "https://ipv4.icanhazip.com"
            "https://api.ipify.org"
            "https://ipinfo.io/ip"
        )
        local resp cand
        for api in "${v4_apis[@]}"; do
            if [[ -n "$RAW_PROXY" && $PROXY_IS_SOCKS -eq 1 ]]; then
                resp=$(curl_q ${USE_NIC:+--interface "$USE_NIC"} -4 -x "$PROXY_LOCAL" -fsS --max-time 4 "$api" 2>/dev/null || true)
            elif [[ -n "$RAW_PROXY" ]]; then
                resp=$(curl_q ${USE_NIC:+--interface "$USE_NIC"} -x "$PROXY_REMOTE" -fsS --max-time 4 "$api" 2>/dev/null || true)
            else
                resp=$(curl_q ${USE_NIC:+--interface "$USE_NIC"} -4 -fsS --max-time 3 "$api" 2>/dev/null || true)
            fi
            if [[ "$resp" == *"{"* ]]; then
                cand=$(printf '%s' "$resp" | jq -r '.ip // empty' 2>/dev/null || true)
            else
                cand=$(printf '%s' "$resp" | tr -d '[:space:]')
            fi
            if is_valid_ipv4 "$cand"; then
                IPV4="$cand"
                HAS_V4=1
                break
            fi
        done
    fi

    if [[ $CHECK_V6 -eq 1 ]]; then
        local -a v6_apis=(
            "https://6.iplark.com/ip"
            "https://ipv6.icanhazip.com"
            "https://api6.ipify.org"
            "https://v6.ipinfo.io/ip"
        )
        local resp cand
        for api in "${v6_apis[@]}"; do
            if [[ -n "$RAW_PROXY" ]]; then
                resp=$(curl_q ${USE_NIC:+--interface "$USE_NIC"} -x "$PROXY_REMOTE" -fsS --max-time 4 "$api" 2>/dev/null || true)
            else
                resp=$(curl_q ${USE_NIC:+--interface "$USE_NIC"} -6 -fsS --max-time 3 "$api" 2>/dev/null || true)
            fi
            cand=$(printf '%s' "$resp" | tr -d '[:space:]')
            if is_valid_ipv6 "$cand"; then
                IPV6="$cand"
                HAS_V6=1
                break
            fi
        done
    fi
}

mask_ip() {
    local ip="$1"
    if [[ "$ip" == *:* ]]; then
        awk -F: '{
            g1 = ($1 != "" ? $1 : "0")
            g2 = ($2 != "" ? $2 : "0")
            printf "%s:%s:*:*:*:*:*:*", g1, g2
        }' <<<"$ip"
    else
        IFS='.' read -r a b _ _ <<<"$ip"
        printf "%s.%s.*.*" "$a" "$b"
    fi
}

mask_prefix() {
    local pfx="$1"
    if [[ -z "$pfx" || $FULL_IP -eq 1 ]]; then
        printf '%s' "$pfx"
        return
    fi
    local mask_part="" addr_part="$pfx"
    if [[ "$pfx" == */* ]]; then
        addr_part="${pfx%%/*}"
        mask_part="/${pfx#*/}"
    fi
    if [[ "$addr_part" == *:* ]]; then
        local plen="${pfx#*/}"
        if [[ "$pfx" == */* && "$plen" =~ ^[0-9]+$ ]] && ((plen <= 32)); then
            awk -F: -v m="$mask_part" '{
                g1 = ($1 != "" ? $1 : "0")
                g2 = ($2 != "" ? $2 : "0")
                printf "%s:%s::%s", g1, g2, m
            }' <<<"$addr_part"
        else
            awk -F: -v m="$mask_part" '{
                g1 = ($1 != "" ? $1 : "0")
                g2 = ($2 != "" ? $2 : "0")
                printf "%s:%s:*::%s", g1, g2, m
            }' <<<"$addr_part"
        fi
    elif [[ "$addr_part" =~ ^([0-9]+)\.([0-9]+)\.[0-9]+\.[0-9]+[[:space:]]*-[[:space:]]*([0-9]+)\.([0-9]+)\.[0-9]+\.[0-9]+$ ]]; then
        printf "%s.%s.*.* - %s.%s.*.*" "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}" "${BASH_REMATCH[4]}"
    elif [[ "$addr_part" =~ ^([0-9]+)\.([0-9]+)\. ]]; then
        printf "%s.%s.*.*%s" "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "$mask_part"
    else
        printf '%s' "$pfx"
    fi
}

# ----------------------------- Dependencies -----------------------------------
ensure_dependencies() {
    [[ $MODE_NO_DEP -eq 1 ]] && return 0
    local -a missing=()
    command -v curl >/dev/null 2>&1 || missing+=("curl")
    command -v jq >/dev/null 2>&1 || missing+=("jq")
    command -v dig >/dev/null 2>&1 || missing+=("dnsutils")
    command -v openssl >/dev/null 2>&1 || missing+=("openssl")
    command -v nc >/dev/null 2>&1 || missing+=("netcat")

    if ((${#missing[@]} == 0)); then
        return 0
    fi

    # Only curl and jq are strictly fatal; dig/nc/openssl have fallbacks unless -y is given
    if command -v curl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 && [[ $MODE_YES_DEP -eq 0 ]]; then
        return 0
    fi

    if [[ $(id -u) -ne 0 ]] && ! sudo -n true 2>/dev/null; then
        echo -e "${Font_Red}${Font_B}${L[err_dep]}${Font_Suffix}" >&2
        exit 3
    fi

    if [[ $MODE_YES_DEP -eq 0 && -t 0 ]]; then
        read -r -p "Missing packages (${missing[*]}). Install now? [y/N]: " ans
        [[ "$ans" =~ ^[Yy] ]] || exit 3
    fi

    local sudo_cmd=""
    [[ $(id -u) -ne 0 ]] && sudo_cmd="sudo"

    if [[ -f /etc/os-release ]]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        case "$ID" in
            ubuntu|debian|linuxmint)
                $sudo_cmd apt-get update -qq && $sudo_cmd apt-get install -y -qq curl jq dnsutils netcat-openbsd openssl ;;
            centos|rhel|rocky|almalinux|fedora)
                $sudo_cmd dnf install -y curl jq bind-utils nmap-ncat openssl 2>/dev/null || \
                $sudo_cmd yum install -y curl jq bind-utils nmap-ncat openssl ;;
            alpine)
                $sudo_cmd apk add --no-cache curl jq bind-tools netcat-openbsd openssl ;;
            arch|manjaro)
                $sudo_cmd pacman -Sy --noconfirm curl jq bind gnu-netcat openssl ;;
        esac
    elif [[ "$(uname)" == "Darwin" ]] && command -v brew >/dev/null 2>&1; then
        brew install curl jq bind netcat openssl
    fi

    if ! command -v curl >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
        echo -e "${Font_Red}${Font_B}${L[err_dep]}${Font_Suffix}" >&2
        exit 3
    fi
}

# ----------------------------- DNS Unlock Method Check ------------------------
check_dns_unlock_method() {
    local domain="$1"
    if [[ -n "$RAW_PROXY" ]] || ! command -v dig >/dev/null 2>&1; then
        echo "native"
        return
    fi
    local sub="test${RANDOM}${RANDOM}.${domain}"
    local rand_ans
    rand_ans=$(dig +short +time=1 +tries=1 "$sub" A 2>/dev/null | grep -E '^[0-9]+\.' | head -n 1)
    if [[ -n "$rand_ans" ]]; then
        # Exclude domains with official authoritative wildcard DNS (e.g. *.www.reddit.com -> Fastly)
        local pub_rand
        pub_rand=$(dig +short +time=1 +tries=1 @1.1.1.1 "$sub" A 2>/dev/null | grep -E '^[0-9]+\.' | head -n 1)
        [[ -z "$pub_rand" ]] && pub_rand=$(dig +short +time=1 +tries=1 @8.8.8.8 "$sub" A 2>/dev/null | grep -E '^[0-9]+\.' | head -n 1)
        if [[ -z "$pub_rand" ]]; then
            echo "dns"
            return
        fi
    fi
    local ip_ans
    ip_ans=$(dig +short +time=1 +tries=1 "$domain" A 2>/dev/null | grep -E '^[0-9]+\.' | head -n 1)
    if [[ "$ip_ans" =~ ^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[0-1])\.|198\.1[89]\.) ]]; then
        echo "dns"
        return
    fi
    echo "native"
}

# ==============================================================================
# Stage 1: Multi-Source IP Quality Databases (Parallel)
# ==============================================================================

probe_db_ippure() {
    local stack="$1" ip="$2" out="$3"
    local resp
    resp=$(curl_s "$stack" "https://my.ippure.com/v1/info" -fsS --max-time 8 \
        -H "Origin: https://ippure.com" -H "Referer: https://ippure.com/" 2>/dev/null || true)
    if [[ -z "$resp" ]] || ! jq -e . >/dev/null 2>&1 <<<"$resp"; then
        return 0
    fi
    local r_ip asn org cc country region city tz lat lon post score is_res is_bcast
    r_ip=$(jq -r '.ip // empty' <<<"$resp")
    # Ensure response matches target IP
    [[ -n "$r_ip" && "${r_ip,,}" != "${ip,,}" ]] && return 0
    asn=$(jq -r '.asn // empty' <<<"$resp")
    org=$(jq -r '.asOrganization // empty' <<<"$resp")
    cc=$(jq -r '.countryCode // empty' <<<"$resp")
    country=$(jq -r '.country // empty' <<<"$resp")
    region=$(jq -r '.region // empty' <<<"$resp")
    city=$(jq -r '.city // empty' <<<"$resp")
    tz=$(jq -r '.timezone // empty' <<<"$resp")
    lat=$(jq -r '.latitude // empty' <<<"$resp")
    lon=$(jq -r '.longitude // empty' <<<"$resp")
    post=$(jq -r '.postalCode // empty' <<<"$resp")
    score=$(jq -r '.fraudScore // empty' <<<"$resp")
    is_res=$(jq -r 'if .isResidential == null then "" else (.isResidential|tostring) end' <<<"$resp")
    is_bcast=$(jq -r 'if .isBroadcast == null then "" else (.isBroadcast|tostring) end' <<<"$resp")

    local utype="" srv=""
    if [[ "$is_res" == "true" ]]; then
        utype="isp"
        srv="false"
    elif [[ "$is_res" == "false" ]]; then
        utype="hosting"
        srv="true"
    fi

    cat <<EOF >"$out"
asn=$asn
org=$org
cc=$cc
country=$country
region=$region
city=$city
tz=$tz
lat=$lat
lon=$lon
post=$post
score=$score
is_res=$is_res
is_bcast=$is_bcast
utype=$utype
srv=$srv
EOF
}

probe_db_ipforai() {
    local stack="$1" ip="$2" out="$3"
    local resp
    resp=$(curl_s "$stack" "https://ipforai.cc/api/ip-profile?ip=${ip}" -fsS --max-time 10 2>/dev/null || true)
    if [[ -z "$resp" || "$resp" != *"{"* ]]; then
        resp=$(curl_aux -fsS --max-time 10 "https://ipforai.cc/api/ip-profile?ip=${ip}")
    fi
    if [[ -z "$resp" ]] || ! jq -e '.ip' >/dev/null 2>&1 <<<"$resp"; then
        return 0
    fi

    jq -r '
        def s(x): if x == null then "" else (x|tostring|gsub("[\r\n]"; " ")) end;
        "asn=" + s(.asn.asn),
        "org=" + s(.asn.asName),
        "as_org=" + s(.asMetadata.description // .ownershipProfile.asnEntity.name // .asn.asName // .peeringdbMetadata.name),
        "rdap_org=" + (s(.rdapProfile.orgName) | sub("[[:space:]]+(?i:administrator|admin|abuse|noc|technical|tech|contact|role|manager)$"; "")),
        "rdap_pfx=" + s(.rdapProfile.prefix),
        "cc=" + s(.geo.countryCode),
        "reg_cc=" + s(.geo.registeredCountryCode // .rdapProfile.countryCode // .asMetadata.countryCode),
        "country_en=" + s(.geo.countryName),
        "country_zh=" + s(.geo.countryNameZh),
        "region_en=" + s(.geo.region),
        "region_zh=" + s(.geo.regionNameZh),
        "city_en=" + s(.geo.city),
        "city_zh=" + s(.geo.cityNameZh),
        "lat=" + s(.geo.latitude),
        "lon=" + s(.geo.longitude),
        "post=" + s(.geo.zipCode),
        "tz=" + s(.geo.timezone),
        "ptr=" + s(.rdnsProfile.hostname),
        "net_type=" + s(.networkProfile.ipType),
        "access_type=" + s(.accessProfile.accessType),
        "as_cat=" + s(.asMetadata.category // .peeringdbMetadata.category // .ownershipProfile.asnEntity.category),
        "dual_isp=" + s(.ownershipProfile.dualIspStatus),
        "route_type=" + s(.routingProfile.routeType),
        "px_is_proxy=" + s(.riskProfile.isProxy),
        "px_type=" + s(.riskProfile.proxyType),
        "px_usage=" + s(.riskProfile.usageType),
        "px_threat=" + s(.riskProfile.threat),
        "px_risk=" + s(.riskProfile.riskLevel),
        "env_score=" + s(.score.environmentScore),
        "env_label=" + s(.score.levelLabel),
        "sub_org=" + s(.ownershipProfile.subnetEntity.name),
        "sub_pfx=" + s(.ownershipProfile.subnetEntity.prefix),
        "sub_cat_en=" + s(.ownershipProfile.subnetEntity.category),
        "sub_cat_zh=" + s(.ownershipProfile.subnetEntity.categoryLabel),
        "sub_src=" + s(.ownershipProfile.subnetEntity.source),
        "lease_matched=" + s(.ownershipProfile.leaseMarket.matched),
        "lease_name=" + s(.ownershipProfile.leaseMarket.providerLabel // .ownershipProfile.leaseMarket.provider),
        "lease_mnt=" + s(.ownershipProfile.leaseMarket.evidence),
        "lease_pfx=" + s(.ownershipProfile.leaseMarket.prefix),
        "as_reg=" + s(.asMetadata.registered),
        "sh_drop=" + s(.abuseProfile.spamhausDrop.matched),
        "claude_policy=" + s([.products.products[]? | select(.serviceId=="claude") | .regionPolicyStatus][0]),
        "chatgpt_policy=" + s([.products.products[]? | select(.serviceId=="chatgpt") | .regionPolicyStatus][0])
    ' <<<"$resp" >"$out"
}

probe_authoritative_rir() {
    local ip="$1" out="$2"
    local sub_dir="${out}_tmp"
    mkdir -p "$sub_dir"

    rir_fetch() {
        local url="$1" tm="${2:-10}" res=""
        if [[ -n "${RAW_PROXY:-}" && -n "${PROXY_REMOTE:-}" ]]; then
            local -a px_args=(-x "$PROXY_REMOTE")
            [[ -n "${USE_NIC:-}" ]] && px_args=(--interface "$USE_NIC" "${px_args[@]}")
            res=$(curl -q -A "$UA_CHROME" "${px_args[@]}" -fsSL --connect-timeout 4 --max-time "$tm" --retry 1 -- "$url" 2>/dev/null || true)
        elif [[ -n "${USE_NIC:-}" ]]; then
            res=$(curl -q -A "$UA_CHROME" --noproxy '*' --interface "$USE_NIC" -fsSL --connect-timeout 4 --max-time "$tm" --retry 1 -- "$url" 2>/dev/null || true)
        else
            res=$(curl -q -A "$UA_CHROME" -fsSL --connect-timeout 4 --max-time "$tm" --retry 1 -- "$url" 2>/dev/null || true)
        fi
        [[ -n "$res" && "$res" == *"{"* ]] && printf '%s' "$res" || true
    }

    # Wave 1: Query official RIPE NCC RIS/RIR/WHOIS/History & 5-RIR authoritative RDAP in parallel
    (
        rir_fetch "https://stat.ripe.net/data/network-info/data.json?resource=${ip}" 10 >"$sub_dir/net_raw"
    ) &
    (
        rir_fetch "https://stat.ripe.net/data/rir/data.json?resource=${ip}&lod=2" 10 >"$sub_dir/rir_raw"
    ) &
    (
        rir_fetch "https://stat.ripe.net/data/allocation-history/data.json?resource=${ip}" 10 >"$sub_dir/alloc_raw"
    ) &
    (
        rir_fetch "https://stat.ripe.net/data/whois/data.json?resource=${ip}" 10 >"$sub_dir/whois_raw"
    ) &
    (
        rir_fetch "https://stat.ripe.net/data/routing-history/data.json?resource=${ip}&starttime=2015-01-01" 14 >"$sub_dir/rhist_raw"
    ) &
    (
        local rdap_ip=""
        rdap_ip=$(rir_fetch "https://rdap.arin.net/registry/ip/${ip}" 10)
        if [[ -z "$rdap_ip" ]]; then
            rdap_ip=$(rir_fetch "https://rdap.db.ripe.net/ip/${ip}" 8)
        fi
        [[ -n "$rdap_ip" ]] && printf '%s' "$rdap_ip" >"$sub_dir/rdap_ip_raw"
    ) &
    wait

    local bgp_pfx="" cur_asn=""
    if [[ -s "$sub_dir/net_raw" ]]; then
        bgp_pfx=$(jq -r '.data.prefix // empty' <"$sub_dir/net_raw" 2>/dev/null || true)
        cur_asn=$(jq -r '.data.asns[0] // empty' <"$sub_dir/net_raw" 2>/dev/null || true)
    fi
    if [[ -z "$cur_asn" && -s "$sub_dir/whois_raw" ]]; then
        cur_asn=$(jq -r '[.data.irr_records[]?[]? | select((.key|ascii_downcase)=="origin") | (.value|tostring|sub("^(?i:AS)";""))][0] // empty' <"$sub_dir/whois_raw" 2>/dev/null || true)
    fi

    # Extract chronological BGP hops covering the exact IP
    local raw_hops="[]"
    if [[ -s "$sub_dir/rhist_raw" ]]; then
        raw_hops=$(jq -c --arg q "$ip" '
            def ym(s):
                if (s | length) >= 7 then
                    ((s[0:4] | tonumber? // 0) * 12 + (s[5:7] | tonumber? // 0))
                else 0 end;
            ($q | contains(":")) as $is_v6 |
            (if $is_v6 then 24 else 11 end) as $min_plen |
            (if $is_v6 then 64 else 24 end) as $max_plen |
            (if $is_v6 then 8 else 15 end) as $min_peers |
            [ (.data.by_origin // [])[] |
              .origin as $asn |
              .prefixes[] |
              .prefix as $pfx |
              ((.prefix | split("/")[1] // "0") | tonumber? // 0) as $plen |
              select($plen >= $min_plen and $plen <= $max_plen) |
              [ .timelines[]? | select((.full_peers_seeing // 0) >= $min_peers) |
                { s: (.starttime[0:7] // ""), e: (.endtime[0:7] // "") } |
                select(.s != "" and .e != "")
              ] | sort_by(.s, .e) |
              reduce .[] as $t ([];
                if (length > 0 and (ym($t.s) - ym(.[-1].e)) <= 1) then
                    .[-1].e = (if $t.e > .[-1].e then $t.e else .[-1].e end)
                else . + [$t] end
              ) | .[] | { asn: $asn, pfx: $pfx, plen: $plen, start: .s, end: .e }
            ] | sort_by(.start, .plen, .end)
            | reduce .[] as $item ([];
                if (length > 0 and .[-1].asn == $item.asn) then
                    (if $item.end > .[-1].end or ($item.end == .[-1].end and $item.plen >= .[-1].plen) then
                        .[-1].pfx = $item.pfx | .[-1].plen = $item.plen
                     else . end) |
                    .[-1].end = (if $item.end > .[-1].end then $item.end else .[-1].end end)
                else . + [$item] end
              )
            | . as $arr |
              [ range(0; $arr | length) as $i |
                $arr[$i] as $cur |
                ([ $arr[($i + 1):][] | select(.plen > $cur.plen) | .start ][0] // null) as $child_s |
                (if ($i + 1) < ($arr | length) then $arr[$i + 1].start else null end) as $next_s |
                (if $child_s != null and $cur.end > $child_s then
                    (if $child_s < $cur.start then $cur.start else $child_s end)
                 elif $next_s != null and $cur.plen == $arr[$i + 1].plen and $cur.end > $next_s then
                    $next_s
                 else $cur.end end) as $clamped_end |
                ($cur + { end: (if $clamped_end < $cur.start then $cur.start else $clamped_end end) })
              ]
            | reduce .[] as $item ([];
                if (length > 0 and .[-1].asn == $item.asn) then
                    (if $item.end > .[-1].end or ($item.end == .[-1].end and $item.plen >= .[-1].plen) then
                        .[-1].pfx = $item.pfx | .[-1].plen = $item.plen
                     else . end) |
                    .[-1].end = (if $item.end > .[-1].end then $item.end else .[-1].end end)
                else . + [$item] end
              )
            | (if length > 6 then .[-6:] else . end)
        ' <"$sub_dir/rhist_raw" 2>/dev/null || echo "[]")
    fi

    local csv_asns
    csv_asns=$(jq -r --arg ca "$cur_asn" '([.[].asn] + (if $ca != "" then [$ca] else [] end)) | unique | join(",")' <<<"$raw_hops" 2>/dev/null || true)

    # Wave 2: Query official RIPE AS-Names, DNS RIR TXT mirror, & 5-RIR authoritative RDAP autnum in parallel
    if [[ -n "$csv_asns" ]]; then
        (
            rir_fetch "https://stat.ripe.net/data/as-names/data.json?resource=${csv_asns}" 12 >"$sub_dir/asnames_raw"
        ) &
        if command -v dig >/dev/null 2>&1; then
            (
                local -a asn_list=() q_domains=()
                local a_it
                IFS=',' read -r -a asn_list <<<"$csv_asns"
                for a_it in "${asn_list[@]}"; do
                    [[ "$a_it" =~ ^[0-9]+$ ]] && q_domains+=("AS${a_it}.asn.cymru.com")
                done
                if ((${#q_domains[@]} > 0)); then
                    dig +short +time=2 +tries=2 TXT "${q_domains[@]}" >"$sub_dir/cymru_raw" 2>/dev/null || true
                fi
            ) &
        fi
    fi
    if [[ -n "$cur_asn" ]]; then
        (
            local rdap_as=""
            rdap_as=$(rir_fetch "https://rdap.arin.net/registry/autnum/${cur_asn}" 10)
            if [[ -z "$rdap_as" ]]; then
                rdap_as=$(rir_fetch "https://rdap.db.ripe.net/autnum/${cur_asn}" 8)
            fi
            [[ -n "$rdap_as" ]] && printf '%s' "$rdap_as" >"$sub_dir/rdap_as_raw"
        ) &
    fi
    wait

    # 1. Primary RIR Delegation & Earliest Allocation Date (data/rir + allocation-history)
    local rir_name="" rir_cc="" rir_date_1="" rir_pfx_1="" alloc_rir="" alloc_date="" alloc_pfx=""
    if [[ -s "$sub_dir/rir_raw" ]]; then
        IFS='|' read -r rir_name rir_cc rir_date_1 rir_pfx_1 < <(
            jq -r '
                (.data.rirs // []) as $r |
                if ($r | length) > 0 then
                    (($r[0].rir // "") | sub(" NCC$"; "")) as $rn |
                    (($r[0].country // "") | ascii_upcase) as $rc |
                    ([ $r[]?.registration // "" | select(length >= 10 and (startswith("1970") | not) and (startswith("0001") | not)) | .[0:10] ] | sort | .[0] // "") as $rd |
                    ($r[0].resource // "") as $rp |
                    "\($rn)|\($rc)|\($rd)|\($rp)"
                else "" end
            ' <"$sub_dir/rir_raw" 2>/dev/null || true
        )
    fi
    if [[ -s "$sub_dir/alloc_raw" ]]; then
        IFS='|' read -r alloc_rir alloc_date alloc_pfx < <(
            jq -r '
                (.data.results // {}) | to_entries | map(select(.key != "IANA")) |
                if length > 0 then
                    .[0] as $e |
                    ([$e.value[]?.timelines[]?.starttime // "" | select(length >= 10 and (startswith("1970") | not)) | .[0:10]] | sort | .[0] // "") as $dt |
                    ($e.value[0]?.resource // "") as $ap |
                    "\($e.key | sub(" NCC$"; ""))|\($dt)|\($ap)"
                else "" end
            ' <"$sub_dir/alloc_raw" 2>/dev/null || true
        )
    fi
    local final_rir="${rir_name:-$alloc_rir}"
    local final_rir_pfx="${rir_pfx_1:-$alloc_pfx}"
    local final_rir_date="$rir_date_1"
    if [[ -z "$final_rir_date" || ( -n "$alloc_date" && "$alloc_date" < "$final_rir_date" ) ]]; then
        final_rir_date="$alloc_date"
    fi

    # 2. Parse authoritative 5-RIR RDAP autnum
    if [[ -s "$sub_dir/rdap_as_raw" ]]; then
        jq -r '
            def clean(x): if x == null then "" else (x|tostring|gsub("[\r\n]"; " ")|sub("^[[:space:]]+";"")|sub("[[:space:]]+$";"")) end;
            def is_mnt(s): (s | test("(-MNT$|-NMC$|^MNT-|^MAINT-|^IRT-|^RIPE-NCC|^APNIC-HM|^ARIN-)"; "i"));
            def strip_role(s):
                clean(s)
                | sub("([[:space:]]*-[[:space:]]*|[[:space:]]+)(?i:RIPE NCC Role Handle|RIPE Admin|APNIC Admin|ARIN Admin|Role Handle|NOC Contact|Network Team|Technical Contact|Admin Contact|Abuse Contact|Administrator|Admin|NOC|Abuse|Role|Contact|Manager)$"; "")
                | sub("^[[:space:]]+";"") | sub("[[:space:]]+$";"");
            def all_ents: [ .. | objects | select(has("roles") and (.roles | type == "array")) ];
            (all_ents) as $ents |
            ([ $ents[] | select((.roles | index("registrant")) or ((.handle // "") | test("^ORG-"; "i"))) |
               .handle as $h |
               ([.vcardArray[1][]? | select(.[0]=="fn") | .[3]][0] // "") as $fn |
               select($fn != "" and (is_mnt($fn) | not) and (is_mnt($h // "") | not) and ($fn != ($h // ""))) |
               strip_role($fn)
             ][0] // "") as $t1 |
            ([ $ents[] | select((.roles | index("administrative")) or (.roles | index("technical"))) |
               ([.vcardArray[1][]? | select(.[0]=="fn") | .[3]][0] // "") as $fn |
               select($fn != "" and (is_mnt($fn) | not)) |
               strip_role($fn)
             ][0] // "") as $t2 |
            ([ $ents[] | select(.roles | index("registrant")) | (.handle // "") | ascii_upcase | select(. != "" and (. | startswith("RIPE-NCC") | not)) ] | unique | join(",")) as $mnts |
            ([ .events[]? | select(.eventAction == "registration") | .eventDate[0:10] ][0] // "") as $reg |
            "rdap_as_org=" + (if $t1 != "" then $t1 else $t2 end),
            "rdap_as_mnts=" + $mnts,
            "as_reg=" + $reg
        ' <"$sub_dir/rdap_as_raw" >"$sub_dir/rdap_as" 2>/dev/null || true
    fi

    # 3. Parse authoritative 5-RIR RDAP ip (inetnum / inet6num / NetRange)
    if [[ -s "$sub_dir/rdap_ip_raw" ]]; then
        jq -r --arg qip "$ip" '
            def clean(x): if x == null then "" else (x|tostring|gsub("[\r\n]"; " ")|sub("^[[:space:]]+";"")|sub("[[:space:]]+$";"")) end;
            def is_mnt(s): (s | test("(-MNT$|-NMC$|^MNT-|^MAINT-|^IRT-|^RIPE-NCC|^APNIC-HM|^ARIN-)"; "i"));
            def strip_role(s):
                clean(s)
                | sub("([[:space:]]*-[[:space:]]*|[[:space:]]+)(?i:RIPE NCC Role Handle|RIPE Admin|APNIC Admin|ARIN Admin|Role Handle|NOC Contact|Network Team|Technical Contact|Admin Contact|Abuse Contact|Administrator|Admin|NOC|Abuse|Role|Contact|Manager)$"; "")
                | sub("^[[:space:]]+";"") | sub("[[:space:]]+$";"");
            def ip4_int(s):
                (s | split(".") | map(tonumber? // -1)) as $o |
                if ($o | length) == 4 and ($o | all(. >= 0 and . <= 255)) then
                    ((($o[0] * 256 + $o[1]) * 256 + $o[2]) * 256 + $o[3])
                else -1 end;
            def match_cidr(cidrs; target):
                (ip4_int(target)) as $tv |
                if $tv >= 0 then
                    ([ cidrs[]? | select(.v4prefix != null and .length != null) |
                       (ip4_int(.v4prefix)) as $sv |
                       (pow(2; 32 - (.length | tonumber))) as $sz |
                       select($sv >= 0 and $tv >= $sv and $tv < ($sv + $sz)) |
                       "\(.v4prefix)/\(.length)"
                     ][0] // ([cidrs[]? | select(.v4prefix != null) | "\(.v4prefix)/\(.length)"][0] // ""))
                else
                    ([ cidrs[]? | select(.v6prefix != null and .length != null) | "\(.v6prefix)/\(.length)" ][0] // "")
                end;
            def all_ents: [ .. | objects | select(has("roles") and (.roles | type == "array")) ];
            ((.port43 // "") | ascii_downcase) as $p43 |
            (if ($p43 | contains("ripe")) then "RIPE"
             elif ($p43 | contains("apnic")) then "APNIC"
             elif ($p43 | contains("arin")) then "ARIN"
             elif ($p43 | contains("lacnic")) then "LACNIC"
             elif ($p43 | contains("afrinic")) then "AFRINIC"
             else "" end) as $rrir |
            (all_ents) as $ents |
            ([ $ents[] | select((.roles | index("registrant")) or ((.handle // "") | test("^ORG-"; "i"))) |
               .handle as $h |
               ([.vcardArray[1][]? | select(.[0]=="fn") | .[3]][0] // "") as $fn |
               select($fn != "" and (is_mnt($fn) | not) and (is_mnt($h // "") | not) and ($fn != ($h // "")) and (($fn|ascii_downcase) != "private customer")) |
               strip_role($fn)
             ][0] // "") as $t1 |
            ([ $ents[] | select((.roles | index("administrative")) or (.roles | index("technical"))) |
               .handle as $h |
               ([.vcardArray[1][]? | select(.[0]=="fn") | .[3]][0] // "") as $fn |
               select($fn != "" and (is_mnt($fn) | not) and ($fn != ($h // "")) and (($fn|ascii_downcase) != "private customer")) |
               strip_role($fn)
             ][0] // "") as $t2 |
            ([ $ents[] | (.handle // "") | ascii_upcase | select(. != "" and (. | startswith("RIPE-NCC") | not)) ] | unique | join(",")) as $mnts |
            ([ .events[]? | select(.eventAction == "registration") | .eventDate[0:10] | select(startswith("1970") | not) ][0] // "") as $reg_d |
            ([ .events[]? | select(.eventAction == "last changed") | .eventDate[0:10] | select(startswith("1970") | not) ][0] // "") as $chg_d |
            "rdap_rir=" + $rrir,
            "rdap_pfx=" + match_cidr(.cidr0_cidrs // []; $qip),
            "rdap_name=" + clean(.name),
            "rdap_type=" + clean(.type),
            "rdap_cc=" + (clean(.country) | ascii_upcase | if length == 2 then . else "" end),
            "rdap_org_strict=" + $t1,
            "rdap_org_admin=" + $t2,
            "rdap_ip_mnts=" + $mnts,
            "rdap_reg_date=" + $reg_d,
            "rdap_chg_date=" + $chg_d
        ' <"$sub_dir/rdap_ip_raw" >"$sub_dir/rdap_ip" 2>/dev/null || true
    fi

    # 4. Parse authoritative RIR WHOIS & active-origin IRR route objects + Leasing Marketplaces
    if [[ -s "$sub_dir/whois_raw" ]]; then
        jq -r --arg ca "$cur_asn" '
            def clean(x):
                if x == null then ""
                else (x|tostring|gsub("&amp;"; "&")|gsub("[\r\n]"; " ")|sub("^[[:space:]]+";"")|sub("[[:space:]]+$";""))
                end;
            def detect_lease(m):
                (m | ascii_downcase) as $ml |
                if ($ml | test("netutils-mnt|ipxo|maint-as834")) then "IPXO"
                elif ($ml | test("larus-mnt|mnt-larus|maint-larus")) then "LARUS"
                elif ($ml | test("interlir")) then "InterLIR"
                elif ($ml | test("heficed|kronos-mnt")) then "Heficed"
                elif ($ml | test("brander-mnt|brandergroup")) then "Brander Group"
                elif ($ml | test("hilco-mnt|ipv4global")) then "IPv4.Global"
                elif ($ml | test("daintycloud|alphainfo")) then "AlphaInfo"
                else "" end;
            (.data.records // []) as $all_recs |
            ([ $all_recs[] | select(any(.[]; (.key|ascii_downcase) as $k | $k=="inetnum" or $k=="inet6num" or $k=="netrange" or $k=="cidr")) ]) as $net_recs |
            (if ($net_recs|length) > 0 then $net_recs[-1] elif ($all_recs|length) > 0 then $all_recs[-1] else [] end) as $last |
            ([ $last[]? | select((.key|ascii_downcase) as $k | $k=="cidr" or $k=="inetnum" or $k=="inet6num") | .value | select(contains("/")) ][0] // "") as $wpfx |
            ([ $last[]? | select((.key|ascii_downcase)=="netname") | .value ][0]) as $wnet |
            ([ $last[]? | select((.key|ascii_downcase) as $k | $k=="org-name" or $k=="organization" or $k=="custname" or $k=="owner") | clean(.value) | sub("[[:space:]]+\\([A-Z0-9-]+\\)$"; "") ][0]) as $worg_strict |
            ([ $last[]? | select((.key|ascii_downcase)=="descr") | .value ][0]) as $wdescr |
            ([ $last[]? | select((.key|ascii_downcase)=="country") | clean(.value) | ascii_upcase | select(length == 2) ][0]) as $wcc |
            ([ $last[]? | select((.key|ascii_downcase) as $k | $k=="status" or $k=="nettype") | .value ][0]) as $wstatus |
            ([ $last[]? | select((.key|ascii_downcase)=="mnt-by") | .value | select(test("^(RIPE-NCC|APNIC-HM|ARIN|LACNIC|AFRINIC)"; "i") | not) ][0]) as $wmnt |
            ([ $last[]? | select((.key|ascii_downcase) as $k | $k=="created" or $k=="regdate" or $k=="last-modified" or $k=="updated") | clean(.value) | select(startswith("1970") | not) ][0]) as $wdt |
            ([ (.data.irr_records // [])[] |
               ([ .[]? | select((.key|ascii_downcase)=="origin") | (.value|tostring|sub("^(?i:AS)";"")) ][0] // "") as $orig |
               select($ca == "" or $orig == $ca)
             ]) as $active_irr |
            ([ $active_irr[]?[]? | select((.key|ascii_downcase)=="descr") | clean(.value) | select(test("^(?i:autogen|end user|customer|proxy-registered)"; "i") | not) ][0] // "") as $irr_descr |
            ([ ($last[]? | select((.key|ascii_downcase) as $k | $k=="mnt-by" or $k=="remarks" or $k=="geofeed") | {p: $wpfx, m: clean(.value)}),
               ($active_irr[]? |
                 ([.[]? | select((.key|ascii_downcase) as $k | $k=="route" or $k=="route6") | clean(.value)][0] // "") as $rp |
                 .[]? | select((.key|ascii_downcase) as $k | $k=="mnt-by" or $k=="remarks") | {p: $rp, m: clean(.value)})
             ] | map(. + {l: detect_lease(.m)}) | map(select(.l != "")) | .[0] // null) as $lease |
            "w_pfx=" + clean($wpfx),
            "w_netname=" + clean($wnet),
            "w_org_strict=" + clean($worg_strict),
            "w_descr=" + clean($wdescr),
            "w_cc=" + clean($wcc),
            "w_status=" + clean($wstatus),
            "w_mnt=" + clean($wmnt),
            "w_date=" + (clean($wdt) | if length >= 10 then .[0:10] elif length >= 7 then .[0:7] else . end),
            "irr_descr=" + $irr_descr,
            "auth_lease_matched=" + (if $lease != null then "true" else "" end),
            "auth_lease_name=" + (if $lease != null then $lease.l else "" end),
            "auth_lease_mnt=" + (if $lease != null then $lease.m else "" end),
            "auth_lease_pfx=" + (if $lease != null then $lease.p else "" end)
        ' <"$sub_dir/whois_raw" >"$sub_dir/whois" 2>/dev/null || true
    fi

    # 5. Format BGP Routing History with merged RIPE AS-Names + DNS RIR TXT + RDAP fallback
    local ripe_names_json="{}" cymru_names_json="{}" rdap_cur_org="" names_json="{}"
    if [[ -s "$sub_dir/asnames_raw" ]]; then
        ripe_names_json=$(jq -c '.data.names // {}' <"$sub_dir/asnames_raw" 2>/dev/null || echo "{}")
    fi
    if [[ -s "$sub_dir/cymru_raw" ]]; then
        cymru_names_json=$(jq -Rn '
            [ inputs
              | gsub("^\"|\"$"; "")
              | split("|")
              | select(length >= 5)
              | (.[0] | gsub("[[:space:]]+"; "")) as $k
              | (.[4] | sub("^[[:space:]]+"; "") | sub("[[:space:]]+$"; "") | sub(",[[:space:]]*[A-Z]{2}$"; "")) as $v
              | select(($k | test("^[0-9]+$")) and $v != "")
              | { ($k): $v }
            ] | add // {}
        ' <"$sub_dir/cymru_raw" 2>/dev/null || echo "{}")
    fi
    if [[ -f "$sub_dir/rdap_as" ]]; then
        rdap_cur_org=$(sed -n 's/^rdap_as_org=//p' "$sub_dir/rdap_as" | head -n 1)
    fi
    names_json=$(jq -cn \
        --argjson r "$ripe_names_json" \
        --argjson c "$cymru_names_json" \
        --arg ca "$cur_asn" \
        --arg ro "$rdap_cur_org" '
        (($r | keys) + ($c | keys) + (if $ca != "" and $ro != "" then [$ca] else [] end) | unique) as $ks |
        reduce $ks[] as $k ({};
            ($r[$k] // "") as $rv |
            ($c[$k] // "") as $cv |
            . + { ($k): (
                if ($cv != "" and ($cv | contains(" - ")) and (($rv | contains(" - ")) | not)) then $cv
                elif $rv != "" then $rv
                elif $cv != "" then $cv
                elif ($k == $ca and $ro != "") then $ro
                else "" end
            ) }
        )
    ' 2>/dev/null || echo "$ripe_names_json")

    local cur_ym
    cur_ym=$(date -u +%Y-%m)
    jq -r --argjson names "$names_json" --arg ca "$cur_asn" --arg cym "$cur_ym" '
        def ym(s):
            if (s | length) >= 7 then
                ((s[0:4] | tonumber? // 0) * 12 + (s[5:7] | tonumber? // 0))
            else 0 end;
        def full_clean(raw):
            if raw == null or raw == "" then ""
            else
                (raw | index(" - ")) as $idx |
                (if $idx != null then raw[($idx + 3):]
                 else (raw
                       | sub("^([A-Za-z0-9]+(-[A-Za-z0-9]+)+|AS[A-Za-z0-9_-]+)[[:space:]]+"; "")
                       | (if test("^[A-Z0-9_]{8,}[[:space:]]+[A-Z][a-z]") then sub("^[A-Z0-9_]{8,}[[:space:]]+"; "") else . end))
                 end)
            end
            | sub("^[[:space:]]+"; "") | sub("[[:space:]]+$"; "")
            | (if test("^([A-Za-z0-9&]+),[[:space:]]+\\1\\b") then sub("^[A-Za-z0-9&]+,[[:space:]]+"; "") else . end);
        def trim_words(s; max_l):
            if (s | length) <= max_l then s
            else
                (s | sub(",?[[:space:]]+(?i:Services|Solutions|Communications|Communication|Telecommunications|Telecom|Internet|Holdings|Holding|Network|Networks|Technology|Technologies|Systems)$"; "") | sub("[[:space:]]+$"; "")) as $s1 |
                if ($s1 != s and ($s1 | length) >= 3) then trim_words($s1; max_l)
                elif (s | length) > max_l then (s[0:(max_l - 1)] | sub("[[:space:]]+$"; "")) + ".."
                else s end
            end;
        def short_clean(raw; max_l):
            full_clean(raw)
            | (if test("^.+[[:space:]]+(?i:trading as|d/b/a|dba)[[:space:]]+.+$") then sub("^.+?[[:space:]]+(?i:trading as|d/b/a|dba)[[:space:]]+"; "") else . end)
            | sub(",?[[:space:]]+(?i:LLC|Ltd|Limited|Inc|Incorporated|Corp|Corporation|GmbH|AG|A/S|AB|Oy|S\\.A\\.|S\\.r\\.l\\.|SAS|B\\.V\\.|Pte|Pty|Co|PLC)\\.?$"; "")
            | sub(",?[[:space:]]+(?i:LLC|Ltd|Limited|Inc|Corp|Co)\\.?$"; "")
            | sub("[[:space:]]+$"; "")
            | trim_words(.; max_l);
        def fmt_span(s; e):
            (s | sub("-"; ".")) as $s2 |
            if (ym($cym) - ym(e)) <= 0 then ($s2 + "~__NOW__")
            elif s == e then $s2
            else ($s2 + "~" + (e | sub("-"; ".")))
            end;
        def span_disp_w(sp):
            if (sp | endswith("__NOW__")) then ((sp | sub("__NOW__"; "xxxx")) | length)
            else (sp | length) end;
        (if $ca != "" and ($names[$ca] // "") != "" then "ripe_as_org=" + full_clean($names[$ca]) else empty end),
        (if length > 0 then
            "bgp_hops_data=" + (
                map(
                    fmt_span(.start; .end) as $sp |
                    (("AS" + .asn) | length) as $aw |
                    (39 - $aw - span_disp_w($sp)) as $mxl |
                    (if $mxl < 10 then 10 elif $mxl > 18 then 18 else $mxl end) as $cap |
                    short_clean($names[.asn] // ""; $cap) as $oname |
                    (.pfx // "") + "|" +
                    "AS" + .asn +
                    (if $oname != "" then " [" + $oname + "]" else "" end) +
                    " (" + $sp + ")"
                ) | join(";")
            )
         else empty end)
    ' <<<"$raw_hops" >"$sub_dir/bgp" 2>/dev/null || true

    {
        echo "auth_asn=$cur_asn"
        echo "bgp_pfx=$bgp_pfx"
        echo "rir=$final_rir"
        echo "rir_pfx=$final_rir_pfx"
        echo "rir_date=$final_rir_date"
        echo "rir_cc=$rir_cc"
        [[ -f "$sub_dir/rdap_as" ]] && cat "$sub_dir/rdap_as"
        [[ -f "$sub_dir/rdap_ip" ]] && cat "$sub_dir/rdap_ip"
        [[ -f "$sub_dir/whois" ]] && cat "$sub_dir/whois"
        [[ -f "$sub_dir/bgp" ]] && cat "$sub_dir/bgp"
    } >"$out"
    rm -rf "$sub_dir"
}

probe_db_iplark_ptr() {
    local ip="$1" out="$2"
    local resp ptr
    resp=$(curl_aux -fsS --max-time 5 "https://iplark.com/ipapi/public/ptr?ip=${ip}")
    if [[ -n "$resp" ]] && jq -e . >/dev/null 2>&1 <<<"$resp"; then
        ptr=$(jq -r '.rdns // empty' <<<"$resp")
        [[ -n "$ptr" && "$ptr" != "null" && "$ptr" != "$ip" ]] && echo "ptr=$ptr" >"$out"
    fi
}

probe_db_ipregistry() {
    local stack="$1" ip="$2" out="$3"
    local key="sb69ksjcajfs4c"
    local html
    html=$(curl_aux -fsSL --max-time 5 -A "$UA_CHROME" "https://ipregistry.co")
    if [[ "$html" =~ apiKey=\"([a-zA-Z0-9]+)\" ]]; then
        key="${BASH_REMATCH[1]}"
    fi
    local resp
    resp=$(curl_s "$stack" "https://api.ipregistry.co/${ip}?hostname=true&key=${key}" \
        -fsS --compressed --max-time 8 -A "$UA_CHROME" \
        -H "Origin: https://ipregistry.co" -H "Referer: https://ipregistry.co/" 2>/dev/null || true)
    if [[ -z "$resp" ]]; then
        resp=$(curl_aux -fsS --compressed --max-time 8 -A "$UA_CHROME" \
            -H "Origin: https://ipregistry.co" -H "Referer: https://ipregistry.co/" \
            "https://api.ipregistry.co/${ip}?hostname=true&key=${key}")
    fi
    if [[ -z "$resp" ]] || ! jq -e '.ip' >/dev/null 2>&1 <<<"$resp"; then
        return 0
    fi
    jq -r '
        def b(x): if x == null then "" else (x|tostring) end;
        "utype=" + (.connection.type // ""),
        "ctype=" + (.company.type // ""),
        "cc=" + (.location.country.code // ""),
        "ptr=" + (.hostname // ""),
        "proxy=" + b(.security.is_proxy or .security.is_residential_proxy),
        "tor=" + b(.security.is_tor or .security.is_tor_exit),
        "vpn=" + b(.security.is_vpn),
        "srv=" + b(.security.is_cloud_provider),
        "abuse=" + b(.security.is_abuser or .security.is_attacker or .security.is_threat)
    ' <<<"$resp" >"$out"
}

probe_db_scamalytics() {
    local stack="$1" ip="$2" out="$3"
    local html
    html=$(curl_aux -fsSL --max-time 8 -A "$UA_CHROME" "https://scamalytics.com/ip/${ip}")
    if [[ -z "$html" ]]; then
        html=$(curl_s "$stack" "https://scamalytics.com/ip/${ip}" -fsSL --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    fi
    if [[ -n "$html" && "$html" == *"Fraud Score"* ]]; then
        local score cc vpn tor srv pub_px web_px bot ext_bl proxy="false"
        score=$(printf '%s' "$html" | grep -oE '"score"[[:space:]]*:[[:space:]]*"[0-9]+"' | head -n 1 | grep -oE '[0-9]+')
        [[ -z "$score" ]] && score=$(printf '%s' "$html" | grep -oE 'Fraud Score:[[:space:]]*[0-9]+' | head -n 1 | grep -oE '[0-9]+')
        cc=$(printf '%s' "$html" | awk '/<th>Country Code<\/th>/{getline; gsub(/<[^>]+>|[[:space:]]/, ""); print; exit}')

        extract_scam_row() {
            local label="$1"
            local val
            val=$(printf '%s' "$html" | awk -v lbl="$label" '$0 ~ "<th>"lbl"</th>" {getline; if ($0 ~ />Yes</) print "true"; else if ($0 ~ />No</) print "false"; exit}')
            printf '%s' "$val"
        }
        vpn=$(extract_scam_row "Anonymizing VPN")
        tor=$(extract_scam_row "Tor Exit Node")
        srv=$(extract_scam_row "Server")
        pub_px=$(extract_scam_row "Public Proxy")
        web_px=$(extract_scam_row "Web Proxy")
        bot=$(extract_scam_row "Search Engine Robot")
        if [[ "$pub_px" == "true" || "$web_px" == "true" ]]; then
            proxy="true"
        elif [[ "$pub_px" == "false" && "$web_px" == "false" ]]; then
            proxy="false"
        else
            proxy=""
        fi
        ext_bl=""
        if [[ "$html" =~ \"is_blacklisted_external\"[[:space:]]*:[[:space:]]*(true|false) ]]; then
            ext_bl="${BASH_REMATCH[1]}"
        fi
        cat <<EOF >"$out"
score=$score
cc=$cc
proxy=$proxy
tor=$tor
vpn=$vpn
srv=$srv
abuse=$ext_bl
bot=$bot
EOF
        return 0
    fi

    local resp
    resp=$(curl_s "$stack" "https://ipinfo.check.place/${ip}?db=scamalytics" -fsSL --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -n "$resp" ]] && jq -e '.scamalytics' >/dev/null 2>&1 <<<"$resp"; then
        jq -r '
            def b(x): if x == null then "" else (x|tostring) end;
            "score=" + b(.scamalytics.scamalytics_score),
            "cc=" + b(.external_datasources.maxmind_geolite2.ip_country_code),
            "proxy=" + b(.external_datasources.firehol.is_proxy),
            "tor=" + b(.external_datasources.x4bnet.is_tor),
            "vpn=" + b(.scamalytics.scamalytics_proxy.is_vpn),
            "srv=" + b(.scamalytics.scamalytics_proxy.is_datacenter),
            "abuse=" + b(.scamalytics.is_blacklisted_external),
            "bot=" + b(.external_datasources.x4bnet.is_blacklisted_spambot)
        ' <<<"$resp" >"$out"
    fi
}

probe_db_ipinfo() {
    local stack="$1" ip="$2" out="$3"
    local resp
    resp=$(curl_s "$stack" "https://ipinfo.io/widget/demo/${ip}" -fsS --max-time 6 \
        -A "$UA_CHROME" -H "Referer: https://ipinfo.io/" 2>/dev/null || true)
    if [[ -z "$resp" ]] || ! jq -e '.data.ip' >/dev/null 2>&1 <<<"$resp"; then
        resp=$(curl_aux -fsS --max-time 6 -A "$UA_CHROME" -H "Referer: https://ipinfo.io/" \
            "https://ipinfo.io/widget/demo/${ip}")
    fi
    if [[ -z "$resp" ]] || ! jq -e '.data.ip' >/dev/null 2>&1 <<<"$resp"; then
        return 0
    fi
    jq -r '
        def b(x): if x == null then "" else (x|tostring) end;
        .data as $d |
        ($d.asn.type // "") as $at |
        ($d.company.type // $at) as $ct |
        "cc=" + ($d.country // ""),
        "ctype=" + $ct,
        "utype=" + (
            if $d.privacy.tor == true then "tor"
            elif $d.privacy.vpn == true then "vpn"
            elif ($d.privacy.proxy == true or $d.privacy.relay == true) then "proxy"
            elif $d.privacy.hosting == true then "hosting"
            else $at end
        ),
        "proxy=" + b(($d.privacy.proxy == true) or ($d.privacy.relay == true)),
        "tor=" + b($d.privacy.tor),
        "vpn=" + b($d.privacy.vpn),
        "srv=" + b($d.privacy.hosting)
    ' <<<"$resp" >"$out"
}

probe_db_ipwhois() {
    local stack="$1" ip="$2" out="$3"
    local raw decoded
    raw=$(curl_aux -fsSL --max-time 8 -A "$UA_CHROME" \
        -H "Referer: https://ipwhois.io/" \
        -H "Sec-Fetch-Dest: empty" -H "Sec-Fetch-Mode: cors" -H "Sec-Fetch-Site: same-origin" \
        "https://ipwhois.io/documentation?do=live_demo&ip=${ip}&lang=en")
    [[ -z "$raw" ]] && return 0
    decoded=$(jq -r '.html // empty' <<<"$raw" 2>/dev/null | base64 -d 2>/dev/null | \
        sed -E 's/<\/?span[^>]*>//g; s/<[^>]+>[^<]*<\/[^>]+>//g; s/^([[:space:]]*)([a-z_]+)[[:space:]]*\{/\1"\2": {/g' || true)
    if [[ -z "$decoded" ]] || ! jq -e '.success' >/dev/null 2>&1 <<<"$decoded"; then
        return 0
    fi
    jq -r '
        def b(x): if x == null then "" else (x|tostring) end;
        "cc=" + (.country_code // ""),
        "proxy=" + b(.security.proxy),
        "tor=" + b(.security.tor),
        "vpn=" + b(.security.vpn),
        "srv=" + b(.security.hosting)
    ' <<<"$decoded" >"$out"
}

probe_db_ipquery() {
    local ip="$1" out="$2"
    local resp
    resp=$(curl_aux -fsS --max-time 8 "https://api.ipquery.io/${ip}")
    if [[ -z "$resp" ]] || ! jq -e '.ip' >/dev/null 2>&1 <<<"$resp"; then
        return 0
    fi
    jq -r '
        def b(x): if x == null then "" else (x|tostring) end;
        "cc=" + (.location.country_code // ""),
        "score=" + b(.risk.risk_score),
        "proxy=" + b(.risk.is_proxy),
        "tor=" + b(.risk.is_tor),
        "vpn=" + b(.risk.is_vpn),
        "srv=" + b(.risk.is_datacenter),
        "mobile=" + b(.risk.is_mobile),
        "ctype=" + (if .risk.is_datacenter == true then "hosting" elif .risk.is_mobile == true then "mobile" else "isp" end)
    ' <<<"$resp" >"$out"
}

probe_db_ipapi_com() {
    [[ $ALLOW_HTTP -eq 1 ]] || return 0
    local ip="$1" out="$2"
    local resp
    resp=$(curl_aux -fsS --max-time 6 "http://ip-api.com/json/${ip}?fields=66846719")
    if [[ -z "$resp" ]] || ! jq -e '.status == "success"' >/dev/null 2>&1 <<<"$resp"; then
        return 0
    fi
    jq -r '
        def b(x): if x == null then "" else (x|tostring) end;
        "cc=" + (.countryCode // ""),
        "ptr=" + (.reverse // ""),
        "proxy=" + b(.proxy),
        "srv=" + b(.hosting),
        "mobile=" + b(.mobile),
        "utype=" + (if .hosting == true then "hosting" elif .mobile == true then "mobile" else "isp" end)
    ' <<<"$resp" >"$out"
}

# ==============================================================================
# Stage 2: Global Streaming, Social & AI Unlock Probes (Parallel)
# Output format per probe file: status|region|method|extra
# ==============================================================================

write_media_res() {
    local out="$1" st="$2" reg="${3:-}" mth="${4:-}" ext="${5:-}"
    printf "%s|%s|%s|%s\n" "$st" "$reg" "$mth" "$ext" >"$out"
}

probe_media_tiktok() {
    local stack="$1" out="$2"
    local mth
    mth=$(check_dns_unlock_method "tiktok.com")
    local body reg
    body=$(curl_s "$stack" "https://www.tiktok.com/" -fsSL --max-time 10 -A "$UA_CHROME" 2>/dev/null || true)
    [[ "$body" == *"Please wait..."* || -z "$body" ]] && \
        body=$(curl_s "$stack" "https://www.tiktok.com/explore" -fsSL --max-time 10 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        write_media_res "$out" "no" "" ""
        return
    fi
    reg=$(printf '%s' "$body" | grep -oE '"region":"[A-Z]{2}"' | head -n 1 | cut -d'"' -f4)
    if [[ -n "$reg" ]]; then
        write_media_res "$out" "yes" "$reg" "$mth"
        return
    fi
    body=$(curl_s "$stack" "https://www.tiktok.com/" -fsSL --compressed --max-time 10 -A "$UA_CHROME" \
        -H "Accept-Language: en" 2>/dev/null || true)
    reg=$(printf '%s' "$body" | grep -oE '"region":"[A-Z]{2}"' | head -n 1 | cut -d'"' -f4)
    if [[ -n "$reg" ]]; then
        write_media_res "$out" "idc" "$reg" "$mth"
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_media_disney() {
    local stack="$1" out="$2"
    local mth
    mth=$(check_dns_unlock_method "disneyplus.com")
    local auth="Bearer ZGlzbmV5JmJyb3dzZXImMS4wLjA.Cu56AgSfBTDag5NiRA81oLHkDZfu5L3CKadnefEAY84"
    local dev_resp assertion
    dev_resp=$(curl_s "$stack" "https://disney.api.edge.bamgrid.com/devices" -fsS --max-time 10 \
        -A "$UA_CHROME" -X POST -H "authorization: $auth" \
        -H "content-type: application/json; charset=UTF-8" \
        -d '{"deviceFamily":"browser","applicationRuntime":"chrome","deviceProfile":"windows","attributes":{}}' 2>/dev/null || true)
    if [[ -z "$dev_resp" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    if [[ "$dev_resp" == *"403 ERROR"* ]]; then
        write_media_res "$out" "no" "" ""
        return
    fi
    assertion=$(jq -r '.assertion // empty' <<<"$dev_resp" 2>/dev/null || true)
    if [[ -z "$assertion" ]]; then
        write_media_res "$out" "bad" "" ""
        return
    fi
    local tok_body="grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Atoken-exchange&latitude=0&longitude=0&platform=browser&subject_token=${assertion}&subject_token_type=urn%3Abamtech%3Aparams%3Aoauth%3Atoken-type%3Adevice"
    local tok_resp
    tok_resp=$(curl_s "$stack" "https://disney.api.edge.bamgrid.com/token" -sS --max-time 10 \
        -A "$UA_CHROME" -X POST -H "authorization: $auth" -d "$tok_body" 2>/dev/null || true)
    if [[ "$tok_resp" == *"forbidden-location"* || "$tok_resp" == *"403 ERROR"* ]]; then
        write_media_res "$out" "no" "" ""
        return
    fi
    local refresh_tok
    refresh_tok=$(jq -r '.refresh_token // empty' <<<"$tok_resp" 2>/dev/null || true)
    if [[ -z "$refresh_tok" ]]; then
        write_media_res "$out" "no" "" ""
        return
    fi
    local gql_payload
    gql_payload=$(printf '{"query":"mutation refreshToken($input: RefreshTokenInput!) { refreshToken(refreshToken: $input) { activeSession { sessionId } } }","variables":{"input":{"refreshToken":"%s"}}}' "$refresh_tok")
    local gql_resp
    gql_resp=$(curl_s "$stack" "https://disney.api.edge.bamgrid.com/graph/v1/device/graphql" -sSL --max-time 10 \
        -A "$UA_CHROME" -X POST \
        -H "authorization: ZGlzbmV5JmJyb3dzZXImMS4wLjA.Cu56AgSfBTDag5NiRA81oLHkDZfu5L3CKadnefEAY84" \
        -H "content-type: application/json" \
        -d "$gql_payload" 2>/dev/null || true)
    local reg sup
    reg=$(jq -r '.extensions.sdk.session.location.countryCode // empty' <<<"$gql_resp" 2>/dev/null || true)
    sup=$(jq -r 'if .extensions.sdk.session.inSupportedLocation == null then "" else (.extensions.sdk.session.inSupportedLocation|tostring) end' <<<"$gql_resp" 2>/dev/null || true)
    local eff_url
    eff_url=$(curl_s "$stack" "https://www.disneyplus.com/" -sL -o /dev/null --max-time 8 -A "$UA_CHROME" -w '%{url_effective}' 2>/dev/null || true)

    if [[ "$reg" == "JP" ]]; then
        write_media_res "$out" "yes" "JP" "$mth"
    elif [[ -n "$reg" && "$eff_url" == *"unavailable"* ]]; then
        write_media_res "$out" "no" "$reg" ""
    elif [[ -n "$reg" && "$sup" == "true" ]]; then
        write_media_res "$out" "yes" "$reg" "$mth"
    elif [[ -n "$reg" && "$sup" == "false" ]]; then
        write_media_res "$out" "pending" "$reg" "$mth"
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_media_netflix() {
    local stack="$1" out="$2"
    local mth
    mth=$(check_dns_unlock_method "www.netflix.com")
    local r1 r2
    r1=$(curl_s "$stack" "https://www.netflix.com/title/81280792" -sL --max-time 10 -A "$UA_CHROME" -w "\n_URL_:%{url_effective}" 2>/dev/null || true)
    r2=$(curl_s "$stack" "https://www.netflix.com/title/70143836" -sL --max-time 10 -A "$UA_CHROME" -w "\n_URL_:%{url_effective}" 2>/dev/null || true)
    if [[ -z "$r1" && -z "$r2" ]]; then
        write_media_res "$out" "bad" "" ""
        return
    fi
    local reg
    reg=$(printf '%s' "$r2" | sed -n 's/.*"id":"\([A-Za-z-]*\)".*"countryName".*/\1/p' | head -n 1)
    [[ -z "$reg" ]] && reg=$(printf '%s' "$r1" | sed -n 's/.*"id":"\([A-Za-z-]*\)".*"countryName".*/\1/p' | head -n 1)
    if [[ -z "$reg" ]]; then
        reg=$(printf '%s\n%s' "$r1" "$r2" | sed -n 's|.*_URL_:https://www\.netflix\.com/\([a-z][a-z]\)\([-/].*\)\?$|\1|p' | head -n 1)
    fi
    reg="${reg^^}"
    [[ "$reg" == "TITLE" ]] && reg="US"

    local oh1=0 oh2=0
    [[ "$r1" == *"Oh no!"* || "$r1" == *"Not Available"* ]] && oh1=1
    [[ "$r2" == *"Oh no!"* || "$r2" == *"Not Available"* ]] && oh2=1

    if [[ $oh1 -eq 1 && $oh2 -eq 1 ]]; then
        if [[ "$r1" == *"nsExp"* || -n "$reg" ]]; then
            write_media_res "$out" "org" "${reg:-US}" "$mth"
        else
            write_media_res "$out" "no" "" ""
        fi
    elif [[ $oh1 -eq 0 || $oh2 -eq 0 ]]; then
        write_media_res "$out" "yes" "${reg:-US}" "$mth"
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_media_youtube() {
    local stack="$1" out="$2"
    local mth
    mth=$(check_dns_unlock_method "www.youtube.com")
    local body
    body=$(curl_s "$stack" "https://www.youtube.com/premium" -sSL --max-time 10 -A "$UA_CHROME" \
        -H "Accept-Language: en-US,en;q=0.9" \
        -b "CONSENT=YES+cb.20220301-11-p0.en+FX+700" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        write_media_res "$out" "bad" "" ""
        return
    fi

    if [[ "$body" == *"www.google.cn"* ]]; then
        write_media_res "$out" "cn" "CN" ""
        return
    fi
    local reg
    reg=$(printf '%s' "$body" | grep -oE '"(INNERTUBE_CONTEXT_GL|contentRegion)":"[A-Z]{2}"' | head -n 1 | cut -d'"' -f4)
    if [[ "$body" == *"google.com/sorry"* || "$body" == *"g-recaptcha"* ]]; then
        write_media_res "$out" "captcha" "$reg" ""
    elif [[ "$body" == *"Premium is not available in your country"* ]]; then
        write_media_res "$out" "noprem" "$reg" ""
    elif [[ "$body" == *"ad-free"* || "$body" == *"YouTube Premium"* ]]; then
        write_media_res "$out" "yes" "$reg" "$mth"
    else
        write_media_res "$out" "bad" "" ""
    fi
}

probe_media_amazon() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "www.primevideo.com")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local mth
    mth=$(check_dns_unlock_method "www.primevideo.com")
    local body rc=0
    body=$(curl_s "$stack" "https://www.primevideo.com" -sSL --max-time 10 -A "$UA_CHROME" 2>/dev/null) || rc=$?
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" && $rc -eq 6 ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    if [[ "$body" == *'"isServiceRestricted":true'* ]]; then
        write_media_res "$out" "no" "" ""
        return
    fi
    local reg
    reg=$(printf '%s' "$body" | grep -oE '"currentTerritory"[[:space:]]*:[[:space:]]*"[A-Z]{2}"' | head -n 1 | cut -d'"' -f4)
    if [[ -n "$reg" ]]; then
        write_media_res "$out" "yes" "$reg" "$mth"
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_media_spotify() {
    local stack="$1" out="$2"
    local mth
    mth=$(check_dns_unlock_method "www.spotify.com")
    local res code eff_url
    res=$(curl_s "$stack" "https://www.spotify.com/signup" -sL -o /dev/null --max-time 10 -A "$UA_CHROME" \
        -w '%{http_code}|%{url_effective}' 2>/dev/null || true)
    code="${res%%|*}"
    eff_url="${res#*|}"
    if [[ -z "$code" || "$code" == "000" ]]; then
        write_media_res "$out" "bad" "" ""
        return
    fi
    if [[ "$eff_url" == *"why-not-available"* || "$code" == "403" || "$code" == "451" ]]; then
        write_media_res "$out" "no" "" ""
        return
    fi
    local reg=""
    if [[ "$eff_url" =~ spotify\.com/([a-z]{2})(-[a-z]{2,4})?/signup ]]; then
        reg="${BASH_REMATCH[1]^^}"
        [[ "$reg" == "UK" ]] && reg="GB"
        [[ "$reg" == "IN" && "$eff_url" == *"/int/"* ]] && reg=""
    fi
    if [[ "$eff_url" == *"/int/signup"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$code" == "200" ]]; then
        write_media_res "$out" "yes" "${reg:-US}" "$mth"
    else
        write_media_res "$out" "bad" "" ""
    fi
}

probe_media_reddit() {
    local stack="$1" out="$2"
    local mth
    mth=$(check_dns_unlock_method "www.reddit.com")
    local -a extra_res=()
    if [[ "$stack" == "6" && -z "$RAW_PROXY" ]] && command -v dig >/dev/null 2>&1; then
        local v6_ip
        v6_ip=$(dig +short +time=2 AAAA reddit.com 2>/dev/null | grep ':' | head -n 1)
        [[ -z "$v6_ip" ]] && v6_ip=$(dig +short +time=2 AAAA dualstack.reddit.map.fastly.net 2>/dev/null | grep ':' | head -n 1)
        if [[ -n "$v6_ip" ]]; then
            extra_res=(--resolve "www.reddit.com:443:[${v6_ip}]")
        fi
    fi

    # Use TLS 1.3 + HTTP/2 matching Chrome 136 JA4 fingerprint so Fastly does not false-flag clean IPs
    local home_c chat_resp chat_c html reg=""
    home_c=$(curl_s "$stack" "https://www.reddit.com/" -sSL -o /dev/null --http2 --tlsv1.3 --max-time 8 \
        "${extra_res[@]}" -A "$UA_CHROME" \
        -H "Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8" \
        -H "Accept-Language: en-US,en;q=0.9" \
        -H "Sec-CH-UA: $SEC_CH_UA" -H "Sec-CH-UA-Mobile: ?0" -H 'Sec-CH-UA-Platform: "Windows"' \
        -H "Sec-Fetch-Dest: document" -H "Sec-Fetch-Mode: navigate" -H "Sec-Fetch-Site: none" -H "Sec-Fetch-User: ?1" \
        -w '%{http_code}' 2>/dev/null || true)
    if [[ -z "$home_c" || "$home_c" == "000" ]]; then
        home_c=$(curl_s "$stack" "https://www.reddit.com/" -sSL -o /dev/null --max-time 8 \
            "${extra_res[@]}" -A "$UA_CHROME" -w '%{http_code}' 2>/dev/null || true)
    fi

    chat_resp=$(curl_s "$stack" "https://www.reddit.com/svc/shreddit/reddit-chat" -sSL --http2 --tlsv1.3 --compressed --max-time 8 \
        "${extra_res[@]}" -A "$UA_CHROME" \
        -H "Accept: */*" -H "Accept-Language: en-US,en;q=0.9" \
        -H "Referer: https://www.reddit.com/" -H "Origin: https://www.reddit.com" \
        -H "Sec-CH-UA: $SEC_CH_UA" -H "Sec-CH-UA-Mobile: ?0" -H 'Sec-CH-UA-Platform: "Windows"' \
        -H "Sec-Fetch-Dest: empty" -H "Sec-Fetch-Mode: cors" -H "Sec-Fetch-Site: same-origin" \
        -w "\n%{http_code}" 2>/dev/null || true)
    chat_c=$(printf '%s' "$chat_resp" | tail -n 1 | tr -d '\r')
    if [[ -z "$chat_c" || "$chat_c" == "000" ]]; then
        chat_resp=$(curl_s "$stack" "https://www.reddit.com/svc/shreddit/reddit-chat" -sSL --compressed --max-time 8 \
            "${extra_res[@]}" -A "$UA_CHROME" -H "Referer: https://www.reddit.com/" -w "\n%{http_code}" 2>/dev/null || true)
        chat_c=$(printf '%s' "$chat_resp" | tail -n 1 | tr -d '\r')
    fi
    html=$(printf '%s' "$chat_resp" | sed '$d')
    reg=$(printf '%s' "$html" | grep -oE 'country="[A-Z]{2}"' | head -n 1 | cut -d'"' -f2)

    if [[ "$home_c" == "200" && "$chat_c" == "200" ]]; then
        write_media_res "$out" "yes" "$reg" "$mth"
    elif [[ "$home_c" == "200" && "$chat_c" != "403" && "$chat_c" != "429" ]]; then
        write_media_res "$out" "yes" "$reg" "$mth"
    elif [[ "$home_c" == "200" || "$chat_c" == "200" ]]; then
        write_media_res "$out" "limited" "$reg" "$mth"
    elif [[ "$home_c" == "403" || "$chat_c" == "403" || "$home_c" == "451" ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$home_c" == "429" || "$chat_c" == "429" ]]; then
        write_media_res "$out" "limited" "$reg" "$mth"
    else
        write_media_res "$out" "bad" "" ""
    fi
}

# ----------------------------- AI & Search Probes -----------------------------
probe_ai_chatgpt() {
    local stack="$1" out="$2"
    local mth
    mth=$(check_dns_unlock_method "chatgpt.com")
    local r1 r2 trace cc
    r1=$(curl_s "$stack" "https://api.openai.com/compliance/cookie_requirements" -sS --max-time 10 \
        -A "$UA_CHROME" -H "authorization: Bearer null" \
        -H "origin: https://platform.openai.com" -H "referer: https://platform.openai.com/" 2>/dev/null || true)
    r2=$(curl_s "$stack" "https://ios.chat.openai.com/" -sS --max-time 10 -A "$UA_CHROME" 2>/dev/null || true)
    trace=$(curl_s "$stack" "https://chatgpt.com/cdn-cgi/trace" -sS --max-time 6 -A "$UA_CHROME" 2>/dev/null || true)
    cc=$(printf '%s\n' "$trace" | sed -n 's/^loc=//p' | head -n 1)

    if [[ -z "$r1" && -z "$r2" ]]; then
        write_media_res "$out" "bad" "" ""
        return
    fi

    local blk_web=0 blk_app=0
    [[ "$r1" == *"unsupported_country"* || "$r1" == *"not available in your country"* ]] && blk_web=1
    [[ "$r2" == *"VPN"* || "$r2" == *"unsupported_country"* || "$r2" == *"disallowed_isp"* ]] && blk_app=1

    # Known OpenAI unsupported regions fallback if API returned empty
    case "$cc" in
        CN|HK|MO|RU|BY|IR|KP|SY|CU) blk_web=1; blk_app=1 ;;
    esac

    if [[ $blk_web -eq 0 && $blk_app -eq 0 ]]; then
        write_media_res "$out" "yes" "$cc" "$mth"
    elif [[ $blk_web -eq 0 && $blk_app -eq 1 ]]; then
        write_media_res "$out" "web" "$cc" "$mth"
    elif [[ $blk_web -eq 1 && $blk_app -eq 0 ]]; then
        write_media_res "$out" "app" "$cc" "$mth"
    else
        [[ "$cc" == "CN" ]] && write_media_res "$out" "cn" "CN" "" || write_media_res "$out" "no" "$cc" ""
    fi
}

probe_ai_claude() {
    local stack="$1" out="$2"
    local mth
    mth=$(check_dns_unlock_method "claude.ai")
    local api_res api_code web_url trace cc
    api_res=$(curl_s "$stack" "https://api.anthropic.com/v1/messages" -sS --max-time 8 -A "$UA_CHROME" -w "\n%{http_code}" 2>/dev/null || true)
    api_code=$(printf '%s' "$api_res" | tail -n 1 | tr -d '\r')
    web_url=$(curl_s "$stack" "https://claude.ai/" -sL -o /dev/null --max-time 8 -A "$UA_CHROME" -w '%{url_effective}' 2>/dev/null || true)
    trace=$(curl_s "$stack" "https://claude.ai/cdn-cgi/trace" -sS --max-time 6 -A "$UA_CHROME" 2>/dev/null || true)
    cc=$(printf '%s\n' "$trace" | sed -n 's/^loc=//p' | head -n 1)

    if [[ -z "$api_code" || "$api_code" == "000" ]] && [[ -z "$cc" ]]; then
        write_media_res "$out" "bad" "" ""
        return
    fi
    if [[ "$web_url" == *"app-unavailable-in-region"* || "$api_res" == *"forbidden"* && "$api_code" == "403" ]]; then
        [[ "$cc" == "CN" ]] && write_media_res "$out" "cn" "CN" "" || write_media_res "$out" "no" "$cc" ""
        return
    fi
    case "$cc" in
        CN) write_media_res "$out" "cn" "CN" ""; return ;;
        HK|MO|RU|BY|IR|KP|SY|CU) write_media_res "$out" "no" "$cc" ""; return ;;
    esac
    if [[ "$api_code" == "405" || "$api_code" == "401" || "$api_code" == "400" ]]; then
        write_media_res "$out" "yes" "$cc" "$mth"
    elif [[ "$api_code" == "403" ]]; then
        write_media_res "$out" "no" "$cc" ""
    else
        write_media_res "$out" "bad" "$cc" ""
    fi
}

probe_ai_gemini() {
    local stack="$1" out="$2"
    local mth
    mth=$(check_dns_unlock_method "gemini.google.com")
    local consent_ck="CONSENT=YES+cb.20220301-11-p0.en+FX+700"
    local k4_f="${out}.k4" app_f="${out}.app"

    (
        curl_s "$stack" "https://gemini.google.com/_/BardChatUi/data/batchexecute?rpcids=K4WWud&hl=en" \
            -sS --max-time 10 -A "$UA_CHROME" \
            -H "Accept-Language: en-US,en;q=0.9" \
            -b "$consent_ck" \
            --data-urlencode 'f.req=[[["K4WWud","[[0],[\"en-US\"]]",null,"generic"]]]' >"$k4_f" 2>/dev/null || true
    ) &
    (
        curl_s "$stack" "https://gemini.google.com/app?hl=en" \
            -sSL --max-time 10 -A "$UA_CHROME" \
            -H "Accept-Language: en-US,en;q=0.9" \
            -b "$consent_ck" \
            -w "\n_CODE_:%{http_code}|_URL_:%{url_effective}" >"$app_f" 2>/dev/null || true
    ) &
    wait

    local raw="" app_raw="" kline="" loc_str="" cc="" a3="" app_meta="" app_code="" app_url=""
    [[ -f "$k4_f" ]] && raw=$(cat "$k4_f")
    [[ -f "$app_f" ]] && app_raw=$(cat "$app_f")
    rm -f "$k4_f" "$app_f"

    if [[ -n "$raw" ]]; then
        kline=$(printf '%s\n' "$raw" | grep '"K4WWud"' | head -n 1)
        if [[ -n "$kline" ]]; then
            loc_str=$(printf '%s' "$kline" | jq -r '.[] | select(.[0]=="wrb.fr" and .[1]=="K4WWud") | .[2] | fromjson | .[0][0] // empty' 2>/dev/null | head -n 1 || true)
            if [[ -z "$loc_str" ]]; then
                loc_str=$(printf '%s' "$kline" | sed -n 's/.*\[\[\\"\([^\\"]*\)\\",\\"SWML_DESCRIPTION.*/\1/p' | head -n 1)
            fi
        fi
    fi

    if [[ -n "$app_raw" ]]; then
        app_meta=$(printf '%s\n' "$app_raw" | grep '^_CODE_:' | tail -n 1 | tr -d '\r')
        if [[ "$app_meta" =~ ^_CODE_:([0-9]+)\|_URL_:(.*)$ ]]; then
            app_code="${BASH_REMATCH[1]}"
            app_url="${BASH_REMATCH[2]}"
        fi
        a3=$(printf '%s' "$app_raw" | grep -oE ',2,1,200,"[A-Z]{3}"' | head -n 1 | cut -d'"' -f2)
    fi

    local cc_loc="" cc_a3=""
    [[ -n "$loc_str" ]] && cc_loc=$(country_name_to_iso2 "$loc_str")
    [[ -n "$a3" ]] && cc_a3=$(iso3_to_iso2 "$a3")
    cc="${cc_loc:-$cc_a3}"

    if [[ -z "$loc_str" && -z "$cc" ]]; then
        local g_home g_foot
        g_home=$(curl_s "$stack" "https://www.google.com/?hl=en" -sSL --max-time 6 -A "$UA_CHROME" \
            -H "Accept-Language: en-US,en;q=0.9" -b "$consent_ck" 2>/dev/null || true)
        g_foot=$(printf '%s' "$g_home" | sed -n 's/.*class="[^"]*O3yKUb[^"]*"[^>]*>[[:space:]]*\([^<]*\)[[:space:]]*<.*/\1/p' | head -n 1)
        if [[ -n "$g_foot" ]]; then
            loc_str="$g_foot"
            cc=$(country_name_to_iso2 "$loc_str")
        fi
    fi

    loc_str=$(printf '%s' "$loc_str" | tr -d '\r\n' | tr '|' '/' | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
    if [[ -z "$loc_str" && -n "$cc" ]]; then
        loc_str=$(LANG_CODE="en" iso2_to_display_name "$cc")
    fi

    if [[ -z "$loc_str" && ( -z "$app_code" || "$app_code" == "000" ) ]]; then
        write_media_res "$out" "bad" "" "" ""
        return
    fi

    if [[ "$cc" == "CN" || "$app_url" == *"google.cn"* ]]; then
        write_media_res "$out" "cn" "CN" "" "$loc_str"
    elif [[ "$app_url" == *"google.com/sorry"* || "$raw" == *"google.com/sorry"* || "$app_code" == "429" ]]; then
        write_media_res "$out" "captcha" "$cc" "" "$loc_str"
    elif [[ "$app_url" == *"/faq"* || "$app_url" == *"unavailable"* || "$app_url" == *"support.google.com"* || "$app_code" == "403" || "$app_code" == "451" ]]; then
        write_media_res "$out" "no" "$cc" "" "$loc_str"
    else
        case "$cc" in
            HK|MO|RU|BY|IR|KP|SY|CU)
                write_media_res "$out" "no" "$cc" "" "$loc_str" ;;
            *)
                if [[ -n "$loc_str" || "$app_code" == "200" ]]; then
                    write_media_res "$out" "yes" "$cc" "$mth" "$loc_str"
                else
                    write_media_res "$out" "bad" "$cc" "" "$loc_str"
                fi
                ;;
        esac
    fi
}

probe_ai_grok() {
    local stack="$1" out="$2"
    local mth
    mth=$(check_dns_unlock_method "grok.com")
    local api_code trace cc
    api_code=$(curl_s "$stack" "https://api.x.ai/v1/models" -sS -o /dev/null --max-time 8 -A "$UA_CHROME" -w '%{http_code}' 2>/dev/null || true)
    trace=$(curl_s "$stack" "https://grok.com/cdn-cgi/trace" -sS --max-time 6 -A "$UA_CHROME" 2>/dev/null || true)
    cc=$(printf '%s\n' "$trace" | sed -n 's/^loc=//p' | head -n 1)

    if [[ -z "$api_code" || "$api_code" == "000" ]]; then
        write_media_res "$out" "bad" "" ""
        return
    fi
    case "$cc" in
        CN) write_media_res "$out" "cn" "CN" ""; return ;;
        RU|BY|IR|KP|SY|CU) write_media_res "$out" "no" "$cc" ""; return ;;
    esac
    if [[ "$api_code" == "401" || "$api_code" == "200" || "$api_code" == "400" ]]; then
        write_media_res "$out" "yes" "$cc" "$mth"
    elif [[ "$api_code" == "403" ]]; then
        write_media_res "$out" "no" "$cc" ""
    else
        write_media_res "$out" "limited" "$cc" "$mth"
    fi
}

probe_ai_meta() {
    local stack="$1" out="$2"
    local mth
    mth=$(check_dns_unlock_method "www.meta.ai")
    local ai_f="${out}.ai" ig_f="${out}.ig"

    (
        curl_s "$stack" "https://www.meta.ai/" -sSL --max-time 10 -A "Twitterbot/1.0" \
            -H "Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8" \
            -H "Accept-Language: en-US,en;q=0.9" \
            -w "\n%{http_code}" >"$ai_f" 2>/dev/null || true
    ) &
    (
        curl_s "$stack" "https://www.instagram.com/" -sSL --max-time 10 -A "$UA_CHROME" \
            -H "Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8" \
            -H "Accept-Language: en-US,en;q=0.9" \
            -H "Sec-CH-UA: $SEC_CH_UA" -H "Sec-CH-UA-Mobile: ?0" -H 'Sec-CH-UA-Platform: "Windows"' \
            -H "Sec-Fetch-Dest: document" -H "Sec-Fetch-Mode: navigate" -H "Sec-Fetch-Site: none" >"$ig_f" 2>/dev/null || true
    ) &
    wait

    local resp="" ig_body="" code="" body="" meta_cc="" is_allowed="" tos_reg=""
    [[ -f "$ai_f" ]] && resp=$(cat "$ai_f")
    [[ -f "$ig_f" ]] && ig_body=$(cat "$ig_f")
    rm -f "$ai_f" "$ig_f"

    if [[ -n "$ig_body" ]]; then
        meta_cc=$(printf '%s' "$ig_body" | sed -n 's/.*"PolarisSiteData",\[\],{"country_code":"\([A-Z]\{2\}\)".*/\1/p' | head -n 1)
        [[ -z "$meta_cc" ]] && meta_cc=$(printf '%s' "$ig_body" | grep -oE '"country_code":"[A-Z]{2}"' | head -n 1 | cut -d'"' -f4)
    fi

    if [[ -n "$resp" ]]; then
        code=$(printf '%s' "$resp" | tail -n 1 | tr -d '\r')
        body=$(printf '%s' "$resp" | sed '$d')
    fi
    if [[ -n "$body" ]]; then
        is_allowed=$(printf '%s' "$body" | grep -oE '\\?"isAllowed\\?":(true|false)' | head -n 1 | grep -oE '(true|false)' || true)
        if [[ -z "$meta_cc" ]]; then
            tos_reg=$(printf '%s' "$body" | sed -n 's/.*\\"isAllowed\\":[^,]*,\\"blockReason\\":[^,]*,\\"tosRegion\\":\\"\([A-Z]\{2\}\)\\".*/\1/p' | head -n 1)
            [[ "$tos_reg" == "UK" ]] && tos_reg="GB"
            [[ "$tos_reg" != "EU" ]] && meta_cc="$tos_reg"
        fi
    fi

    if [[ "$meta_cc" == "CN" ]]; then
        write_media_res "$out" "cn" "CN" "" "CN"
        return
    fi

    if [[ -z "$code" || "$code" == "000" ]]; then
        write_media_res "$out" "bad" "$meta_cc" "" "$meta_cc"
        return
    fi

    case "$meta_cc" in
        HK|MO|RU|BY|IR|KP|SY|CU)
            write_media_res "$out" "no" "$meta_cc" "" "$meta_cc"
            return ;;
    esac

    if [[ "$is_allowed" == "false" || "$body" == *"AbraGeoBlockedErrorRoot"* || "${body,,}" == *"not yet available in your country"* ]]; then
        write_media_res "$out" "no" "$meta_cc" "" "$meta_cc"
    elif [[ "$is_allowed" == "true" || ( "$code" == "200" && ( "$body" == *"KadabraRootContainer"* || "$body" == *"AbraRoot"* ) ) ]]; then
        write_media_res "$out" "yes" "$meta_cc" "$mth" "$meta_cc"
    elif [[ "$code" == "403" || "$code" == "451" ]]; then
        write_media_res "$out" "no" "$meta_cc" "" "$meta_cc"
    elif [[ "$code" == "429" ]]; then
        write_media_res "$out" "limited" "$meta_cc" "" "$meta_cc"
    else
        write_media_res "$out" "bad" "$meta_cc" "" "$meta_cc"
    fi
}

# ==============================================================================
# Stage 3: Smart Regional Streaming Unlock Probes (Repaired & Curated)
# ==============================================================================

probe_reg_hbomax() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "www.max.com")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local resp code
    resp=$(curl_s "$stack" "https://www.max.com/" -sLi --max-time 10 -A "$UA_CHROME" -w "\n_CODE_:%{http_code}|_URL_:%{url_effective}" 2>/dev/null || true)
    code=$(printf '%s' "$resp" | sed -n 's/^_CODE_:\([0-9]*\)|.*/\1/p' | tail -n 1)
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    local reg
    reg=$(printf '%s' "$resp" | grep -oE 'countryCode=[A-Z]{2}' | head -n 1 | cut -d= -f2 || true)
    if [[ "$resp" == *"geo-availability"* || "$code" == "403" || "$code" == "451" ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ -n "$reg" && "$code" == "200" ]]; then
        write_media_res "$out" "yes" "$reg" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_peacock() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "www.peacocktv.com")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local res code url
    res=$(curl_s "$stack" "https://www.peacocktv.com/" -sL -o /dev/null --max-time 8 -A "$UA_CHROME" -w '%{http_code}|%{url_effective}' 2>/dev/null || true)
    code="${res%%|*}"; url="${res#*|}"
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$url" == *"unavailable"* || "$code" == "403" || "$code" == "451" ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$code" == "200" ]]; then
        write_media_res "$out" "yes" "US" ""
    else
        write_media_res "$out" "bad" "" ""
    fi
}

probe_reg_paramount() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "www.paramountplus.com")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local res code url
    res=$(curl_s "$stack" "https://www.paramountplus.com/" -sL -o /dev/null --max-time 8 -A "$UA_CHROME" -w '%{http_code}|%{url_effective}' 2>/dev/null || true)
    code="${res%%|*}"; url="${res#*|}"
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    local seg
    seg=$(awk -F'/' '{print toupper($4)}' <<<"$url")
    if [[ "$seg" == "INTL" || "$code" == "403" || "$code" == "451" ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$code" == "200" ]]; then
        [[ ${#seg} -ne 2 ]] && seg="US"
        write_media_res "$out" "yes" "$seg" ""
    else
        write_media_res "$out" "bad" "" ""
    fi
}

probe_reg_hulu_us() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "www.hulu.com")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local resp meta code="" url="" body rc=0
    resp=$(curl_s "$stack" "https://www.hulu.com/welcome" -sSL --compressed --max-time 8 -A "$UA_CHROME" \
        -H "Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8" \
        -H "Accept-Language: en-US,en;q=0.9" \
        -H "Sec-CH-UA: $SEC_CH_UA" -H "Sec-CH-UA-Mobile: ?0" -H 'Sec-CH-UA-Platform: "Windows"' \
        -H "Sec-Fetch-Dest: document" -H "Sec-Fetch-Mode: navigate" -H "Sec-Fetch-Site: none" \
        -w "\n_META_:%{http_code}|%{url_effective}" 2>/dev/null) || rc=$?
    meta=$(printf '%s\n' "$resp" | grep '^_META_:' | tail -n 1 | tr -d '\r')
    if [[ "$meta" =~ ^_META_:([0-9]+)\|(.*)$ ]]; then
        code="${BASH_REMATCH[1]}"
        url="${BASH_REMATCH[2]}"
    fi
    body=$(printf '%s' "$resp" | sed '/^_META_:/d')
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" && $rc -eq 6 ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$url" == *"disneyplus.com"* || "$code" == "403" || "$code" == "451" || "$body" == *"Hulu is available only in the U.S."* || "$body" == *"Reference #"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$code" == "200" ]] && [[ "$body" == *"hulustream"* || "$body" == *"Disney+"* || "$body" == *"Free Trial"* ]]; then
        write_media_res "$out" "yes" "US" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_fubo() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "api.fubo.tv")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local resp
    resp=$(curl_s "$stack" "https://api.fubo.tv/v3/location" -sS --max-time 8 -A "$UA_CHROME" \
        -H "origin: https://www.fubo.tv" -H "referer: https://www.fubo.tv/" 2>/dev/null || true)
    if [[ -z "$resp" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    local cc allowed
    cc=$(jq -r '.country_code2 // empty' <<<"$resp" 2>/dev/null || true)
    allowed=$(jq -r 'if .network_allowed == null then "" else (.network_allowed|tostring) end' <<<"$resp" 2>/dev/null || true)
    if [[ "$resp" == *"NO_SERVICE_IN_COUNTRY"* ]]; then
        write_media_res "$out" "no" "" ""
        return
    fi
    case "$cc" in
        US|CA|ES|FR)
            if [[ "$allowed" == "false" ]]; then
                write_media_res "$out" "idc" "$cc" ""
            else
                write_media_res "$out" "yes" "$cc" ""
            fi
            ;;
        *)
            write_media_res "$out" "no" "" ""
            ;;
    esac
}

probe_reg_tubi() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "tubitv.com")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local resp meta code="" url="" body cc
    resp=$(curl_s "$stack" "https://tubitv.com/" -sSL --compressed --max-time 8 -A "$UA_CHROME" \
        -w "\n_META_:%{http_code}|%{url_effective}" 2>/dev/null || true)
    meta=$(printf '%s\n' "$resp" | grep '^_META_:' | tail -n 1 | tr -d '\r' || true)
    if [[ "$meta" =~ ^_META_:([0-9]+)\|(.*)$ ]]; then
        code="${BASH_REMATCH[1]}"
        url="${BASH_REMATCH[2]}"
    fi
    body=$(printf '%s' "$resp" | sed '/^_META_:/d')
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$url" == *"gdpr.tubi.tv"* || "$url" == *"unavailable"* || "$code" == "403" || "$code" == "451" ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$code" == "200" ]]; then
        cc=$(printf '%s' "$body" | grep -oE '"country":"[A-Z]{2}"' | head -n 1 | cut -d'"' -f4 || true)
        write_media_res "$out" "yes" "${cc:-US}" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_sling() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "www.sling.com")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local res code url
    res=$(curl_s "$stack" "https://www.sling.com/" -sL -o /dev/null --max-time 8 -A "$UA_CHROME" -w '%{http_code}|%{url_effective}' 2>/dev/null || true)
    code="${res%%|*}"; url="${res#*|}"
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$url" == *"geo-block"* || "$code" == "403" || "$code" == "451" ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$code" == "200" ]]; then
        write_media_res "$out" "yes" "US" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

# JP Regional Checks
probe_reg_abema() {
    local stack="$1" out="$2"
    local resp
    resp=$(curl_s "$stack" "https://api.abema.io/v1/ip/check?device=android" -sSL --max-time 8 -A "$UA_ANDROID" 2>/dev/null || true)
    if [[ -z "$resp" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    if [[ "$resp" == *"anonymous_ip"* ]]; then
        write_media_res "$out" "no" "" ""
        return
    fi
    local cc
    cc=$(jq -r '.isoCountryCode // empty' <<<"$resp" 2>/dev/null || true)
    if [[ "$cc" == "JP" ]]; then
        write_media_res "$out" "yes" "JP" ""
    elif [[ -n "$cc" ]]; then
        write_media_res "$out" "limited" "$cc" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_dmmtv() {
    local stack="$1" out="$2"
    local resp
    resp=$(curl_s "$stack" "https://api.beacon.dmm.com/v1/streaming/start" -sS --max-time 8 -A "$UA_CHROME" \
        -X POST -H "Content-Type: application/json" \
        -d '{"player_name":"dmmtv_browser","player_version":"0.0.0","content_type_detail":"VOD_SVOD","content_id":"11uvjcm4fw2wdu7drtd1epnvz","purchase_product_id":null}' 2>/dev/null || true)
    if [[ -z "$resp" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$resp" == *"FOREIGN"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$resp" == *"UNAUTHORIZED"* ]]; then
        write_media_res "$out" "yes" "JP" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_hulujp() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "id.hulu.jp")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local resp meta code="" url="" body
    resp=$(curl_s "$stack" "https://id.hulu.jp/" -sSL --compressed --max-time 8 -A "$UA_CHROME" \
        -H "Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8" \
        -H "Accept-Language: ja,en-US;q=0.9,en;q=0.8" \
        -H "Sec-CH-UA: $SEC_CH_UA" -H "Sec-CH-UA-Mobile: ?0" -H 'Sec-CH-UA-Platform: "Windows"' \
        -H "Sec-Fetch-Dest: document" -H "Sec-Fetch-Mode: navigate" -H "Sec-Fetch-Site: none" \
        -w "\n_META_:%{http_code}|%{url_effective}" 2>/dev/null || true)
    meta=$(printf '%s\n' "$resp" | grep '^_META_:' | tail -n 1 | tr -d '\r' || true)
    if [[ "$meta" =~ ^_META_:([0-9]+)\|(.*)$ ]]; then
        code="${BASH_REMATCH[1]}"
        url="${BASH_REMATCH[2]}"
    fi
    body=$(printf '%s' "$resp" | sed '/^_META_:/d')
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$url" == *"restrict"* || "$code" == "403" || "$code" == "451" || "$body" == *"ご利用いただけません"* || "$body" == *"Reference #"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$code" == "200" && "${body,,}" == *"hulu"* ]]; then
        write_media_res "$out" "yes" "JP" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_tver() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "platform-api.tver.jp")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local r1 uid tok r2 ep r3 proj vref mid sinfo skey target_id r5
    r1=$(curl_s "$stack" "https://platform-api.tver.jp/v2/api/platform_users/browser/create" -sS --max-time 8 -A "$UA_CHROME" \
        -H "content-type: application/x-www-form-urlencoded" -H "origin: https://s.tver.jp" -H "referer: https://s.tver.jp/" \
        --data-raw "device_type=pc" 2>/dev/null || true)
    uid=$(jq -r '.result.platform_uid // empty' <<<"$r1" 2>/dev/null || true)
    tok=$(jq -r '.result.platform_token // empty' <<<"$r1" 2>/dev/null || true)
    if [[ -z "$uid" || -z "$tok" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    r2=$(curl_s "$stack" "https://platform-api.tver.jp/service/api/v1/callNewerDetail/drama?platform_uid=${uid}&platform_token=${tok}" \
        -sS --max-time 8 -A "$UA_CHROME" -H "origin: https://tver.jp" -H "referer: https://tver.jp/" -H "x-tver-platform-type: web" 2>/dev/null || true)
    ep=$(jq -r '.result.contents.contents[0].content.id // empty' <<<"$r2" 2>/dev/null || true)
    if [[ -z "$ep" ]]; then
        ep=$(jq -r '.. | objects | select(.type? == "episode") | .content.id? // empty' <<<"$r2" 2>/dev/null | grep -E '^ep[a-z0-9]+' | head -n 1 || true)
    fi
    if [[ -z "$ep" ]]; then
        write_media_res "$out" "bad" "" ""
        return
    fi
    r3=$(curl_s "$stack" "https://statics.tver.jp/content/episode/${ep}.json" -sS --max-time 6 -A "$UA_CHROME" -H "referer: https://tver.jp/" 2>/dev/null || true)
    proj=$(jq -r '.streaks.projectID // empty' <<<"$r3" 2>/dev/null || true)
    vref=$(jq -r '.streaks.videoRefID // empty' <<<"$r3" 2>/dev/null || true)
    mid=$(jq -r '.streaks.mediaID // empty' <<<"$r3" 2>/dev/null || true)
    if [[ -z "$proj" || ( -z "$vref" && -z "$mid" ) ]]; then
        write_media_res "$out" "bad" "" ""
        return
    fi
    sinfo=$(curl_s "$stack" "https://player.tver.jp/player/streaks_info_v2.json" -sS --max-time 6 -A "$UA_CHROME" -H "referer: https://tver.jp/" 2>/dev/null || true)
    skey=$(jq -r --arg p "$proj" '.[$p].api_key.key01 // empty' <<<"$sinfo" 2>/dev/null || true)
    if [[ -z "$skey" ]]; then
        write_media_res "$out" "bad" "" ""
        return
    fi
    if [[ -n "$vref" ]]; then
        [[ "$vref" == ref:* ]] && target_id="$vref" || target_id="ref:${vref}"
    else
        target_id="$mid"
    fi
    r5=$(curl_s "$stack" "https://playback.api.streaks.jp/v1/projects/${proj}/medias/${target_id}" -sS --max-time 8 -A "$UA_CHROME" \
        -H "X-Streaks-Api-Key: ${skey}" -H "Origin: https://tver.jp" -H "Referer: https://tver.jp/" 2>/dev/null || true)
    if [[ -z "$r5" ]]; then
        write_media_res "$out" "bad" "" ""
    elif [[ "$r5" == *"GEO_RESTRICTED"* || "$r5" == *"COUNTRY_NOT_ALLOWED"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$r5" == *'"sources"'* ]]; then
        write_media_res "$out" "yes" "JP" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_niconico() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "www.nicovideo.jp")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local body
    body=$(curl_s "$stack" "https://www.nicovideo.jp/watch/so23017073" -sSL --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$body" == *"DOMESTIC_VIDEO"* || "$body" == *"FORBIDDEN"* || "$body" == *"同じ地域"* || "$body" == *"notAllowedCountry"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$body" == *"accessRightKey"* ]]; then
        write_media_res "$out" "yes" "JP" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_radiko() {
    local stack="$1" out="$2"
    local body
    body=$(curl_s "$stack" "https://radiko.jp/area" -sS --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$body" == *'class="OUT"'* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "${body^^}" == *"JAPAN"* ]]; then
        write_media_res "$out" "yes" "JP" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_rakuten_jp() {
    local stack="$1" out="$2"
    local body
    body=$(curl_s "$stack" "https://api-live.tv.rakuten.co.jp/v1/contents/387878/playinfo?device_id=2" \
        -sS --max-time 8 -A "$UA_CHROME" \
        -H "origin: https://live.tv.rakuten.co.jp" -H "referer: https://live.tv.rakuten.co.jp/" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$body" == *"IS_FOREIGN"* || "$body" == *"NotDomesticException"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$body" == *"in_vod"* || "$body" == *"status"* ]]; then
        write_media_res "$out" "yes" "JP" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

# TW / HK / SG / KR Regional Checks
probe_reg_bili_tw() {
    local stack="$1" out="$2"
    local body code
    body=$(curl_s "$stack" "https://api.bilibili.com/pgc/player/web/playurl?avid=50762638&cid=100279344&qn=0&type=&otype=json&ep_id=268176&fourk=1&fnver=0&fnval=16&module=bangumi" \
        -sSL --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    code=$(jq -r '.code // empty' <<<"$body" 2>/dev/null || true)
    if [[ "$code" == "0" ]]; then
        write_media_res "$out" "yes" "TW" ""
    elif [[ "$code" == "-10403" ]]; then
        write_media_res "$out" "no" "" ""
    else
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    fi
}

probe_reg_bili_hkmctw() {
    local stack="$1" out="$2"
    local body code
    body=$(curl_s "$stack" "https://api.bilibili.com/pgc/player/web/playurl?avid=18281381&cid=29892777&qn=0&type=&otype=json&ep_id=183799&fourk=1&fnver=0&fnval=16&module=bangumi" \
        -sSL --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    code=$(jq -r '.code // empty' <<<"$body" 2>/dev/null || true)
    if [[ "$code" == "0" ]]; then
        write_media_res "$out" "yes" "HK" ""
    elif [[ "$code" == "-10403" ]]; then
        write_media_res "$out" "no" "" ""
    else
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    fi
}

probe_reg_bili_cn() {
    local stack="$1" out="$2"
    local body code
    body=$(curl_s "$stack" "https://api.bilibili.com/pgc/player/web/playurl?avid=82846771&qn=0&type=&otype=json&ep_id=307247&fourk=1&fnver=0&fnval=16&module=bangumi" \
        -sSL --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    code=$(jq -r '.code // empty' <<<"$body" 2>/dev/null || true)
    if [[ "$code" == "0" ]]; then
        write_media_res "$out" "yes" "CN" ""
    elif [[ "$code" == "-10403" ]]; then
        write_media_res "$out" "no" "" ""
    else
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    fi
}

probe_reg_kktv() {
    local stack="$1" out="$2"
    local body cc allowed
    body=$(curl_s "$stack" "https://api.kktv.me/v3/ipcheck" -sS --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    cc=$(jq -r '.data.country // empty' <<<"$body" 2>/dev/null || true)
    allowed=$(jq -r 'if .data.is_allowed == null then "" else (.data.is_allowed|tostring) end' <<<"$body" 2>/dev/null || true)
    if [[ "$allowed" == "true" ]]; then
        write_media_res "$out" "yes" "${cc:-TW}" ""
    elif [[ "$cc" == "TW" && "$allowed" == "false" ]]; then
        write_media_res "$out" "idc" "TW" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_hami() {
    local stack="$1" out="$2"
    local body code
    body=$(curl_s "$stack" "https://hamivideo.hinet.net/api/play.do?id=OTT_VOD_0000249064&freeProduct=1" -sS --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    code=$(jq -r '.code // empty' <<<"$body" 2>/dev/null || true)
    case "$code" in
        "06001-107") write_media_res "$out" "yes" "TW" "" ;;
        "06001-106") write_media_res "$out" "no" "" "" ;;
        *) [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" "" ;;
    esac
}

probe_reg_4gtv() {
    local stack="$1" out="$2"
    local body data
    body=$(curl_s "$stack" "https://api2.4gtv.tv/Web/IsTaiwanArea" --tlsv1.3 -sS --max-time 8 -A "$UA_CHROME" \
        -H "origin: https://www.4gtv.tv" -H "referer: https://www.4gtv.tv/" 2>/dev/null || true)
    data=$(jq -r '.Data // empty' <<<"$body" 2>/dev/null || true)
    case "$data" in
        "Y") write_media_res "$out" "yes" "TW" "" ;;
        "N") write_media_res "$out" "no" "" "" ;;
        *) [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" "" ;;
    esac
}

probe_reg_catchplay() {
    local stack="$1" out="$2"
    local body code
    body=$(curl_s "$stack" "https://sunapi.catchplay.com/geo" -sS --max-time 8 -A "$UA_CHROME" \
        -H "authorization: Basic NTQ3MzM0NDgtYTU3Yi00MjU2LWE4MTEtMzdlYzNkNjJmM2E0Ok90QzR3elJRR2hLQ01sSDc2VEoy" 2>/dev/null || true)
    code=$(jq -r '.code // empty' <<<"$body" 2>/dev/null || true)
    case "$code" in
        "0") write_media_res "$out" "yes" "$(jq -r '.isoCode // empty' <<<"$body" 2>/dev/null)" "" ;;
        "100016") write_media_res "$out" "no" "" "" ;;
        *) [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" "" ;;
    esac
}

probe_reg_litv() {
    local stack="$1" out="$2"
    local uuid="11111111-2222-4333-8444-555555555555"
    [[ -r /proc/sys/kernel/random/uuid ]] && uuid=$(cat /proc/sys/kernel/random/uuid)
    local body
    body=$(curl_s "$stack" "https://www.litv.tv/api/get-urls-no-auth" -sS --max-time 8 -A "$UA_CHROME" \
        -H "content-type: application/json" -H "origin: https://www.litv.tv" \
        -H "referer: https://www.litv.tv/drama/watch/VOD00328856" \
        --data-raw "{\"AssetId\":\"vod70810-000001M001_1500K\",\"MediaType\":\"vod\",\"puid\":\"${uuid}\"}" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$body" == *"AssetURLs"* || "$body" == *"42000075"* ]]; then
        write_media_res "$out" "yes" "TW" ""
    elif [[ "$body" == *"42000087"* ]]; then
        write_media_res "$out" "no" "" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_mytvsuper() {
    local stack="$1" out="$2"
    local body cc sup
    body=$(curl_s "$stack" "https://www.mytvsuper.com/api/auth/getSession/self/" -sS --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    cc=$(jq -r '.country_code // empty' <<<"$body" 2>/dev/null || true)
    sup=$(jq -r 'if .supported_country == null then "" else (.supported_country|tostring) end' <<<"$body" 2>/dev/null || true)
    if [[ "$cc" == "HK" || "$sup" == "true" ]]; then
        write_media_res "$out" "yes" "HK" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_viutv() {
    local stack="$1" out="$2"
    local body code
    body=$(curl_s "$stack" "https://api.viu.now.com/p8/3/getLiveURL" -sS --max-time 8 -A "$UA_CHROME" \
        -X POST -H "Content-Type: application/json" \
        -d '{"callerReferenceNo":"20210726112323","contentId":"099","contentType":"Channel","channelno":"099","mode":"prod","deviceId":"29b3cb117a635d5b56","deviceType":"ANDROID_WEB"}' 2>/dev/null || true)
    code=$(jq -r '.responseCode // empty' <<<"$body" 2>/dev/null || true)
    case "$code" in
        "SUCCESS") write_media_res "$out" "yes" "HK" "" ;;
        "GEO_CHECK_FAIL") write_media_res "$out" "no" "" "" ;;
        *) [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" "" ;;
    esac
}

probe_reg_viucom() {
    local stack="$1" out="$2"
    local res code url
    res=$(curl_s "$stack" "https://www.viu.com/" -sL -o /dev/null --max-time 8 -A "$UA_CHROME" -w '%{http_code}|%{url_effective}' 2>/dev/null || true)
    code="${res%%|*}"; url="${res#*|}"
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    local reg
    reg=$(awk -F'/' '{print toupper($5)}' <<<"$url")
    if [[ "$reg" == "NO-SERVICE" || "$url" == *"no-service"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$code" == "200" && ${#reg} -eq 2 ]]; then
        write_media_res "$out" "yes" "$reg" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_bglobal() {
    local stack="$1" out="$2"
    local body code
    body=$(curl_s "$stack" "https://api.bilibili.tv/intl/gateway/web/playurl?s_locale=en_US&platform=web&ep_id=347666" -sSL --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    code=$(jq -r '.code // empty' <<<"$body" 2>/dev/null || true)
    case "$code" in
        "0") write_media_res "$out" "yes" "SEA" "" ;;
        "10003003"|"10004001") write_media_res "$out" "no" "" "" ;;
        *) [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" "" ;;
    esac
}

probe_reg_mewatch() {
    local stack="$1" out="$2"
    local body
    body=$(curl_s "$stack" "https://cdn.mewatch.sg/api/items/97098/videos?delivery=stream%2Cprogressive&ff=idp%2Cldp%2Crpt%2Ccd&lang=en&resolution=External&segments=all" \
        -sS --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$body" == *'"code":8002'* || "$body" == *"not permitted"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "${body,,}" == *"stream"* ]]; then
        write_media_res "$out" "yes" "SG" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_iqiyi() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "www.iq.com")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local hdrs reg
    hdrs=$(curl_s "$stack" "https://www.iq.com/" -sSL -D - -o /dev/null --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    reg=$(printf '%s' "$hdrs" | grep -oE 'mod=[a-z]+' | head -n 1 | cut -d= -f2 | tr '[:lower:]' '[:upper:]' || true)
    [[ "$reg" == "NTW" ]] && reg="TW"
    if [[ -n "$reg" ]]; then
        write_media_res "$out" "yes" "$reg" ""
    else
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    fi
}

probe_reg_wavve() {
    local stack="$1" out="$2"
    local body
    body=$(curl_s "$stack" "https://apis.wavve.com/fz/streaming?device=pc&partner=pooq&apikey=E5F3E0D30947AA5440556471321BB6D9&credential=none&service=wavve&pooqzone=none&region=kor&drm=pr&targetage=all&contentid=MV_C3001_C300000012559&contenttype=movie&hdr=sdr&videocodec=avc&audiocodec=ac3&issurround=n&format=normal&withinsubtitle=n&action=dash&protocol=dash&quality=auto&deviceModelId=Windows%2010&guid=1a8e9c88-6a3b-11ed-8584-eed06ef80652&lastplayid=none&authtype=cookie&isabr=y&ishevc=n" \
        -sSL --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$body" == *"warning_kr"* || "$body" == *"warning_en"* || "$body" == *"403 Forbidden"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$body" == *"playurl"* || "$body" == *"resultcode"* ]]; then
        write_media_res "$out" "yes" "KR" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_navertv() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "creatorhub-api.naver.com")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local body hcode err
    body=$(curl_s "$stack" "https://creatorhub-api.naver.com/api/v9.0/clipviewer/card?userInteraction=true&seedType=SPECIFIC&seedMediaId=D5F6002B12B06B813F71A4FF41F6242F3596&serviceType=NAVER_TV&mediaType=SHORT_FORM" \
        -sS --max-time 8 -A "$UA_CHROME" \
        -H "Origin: https://m.naver.com" -H "Referer: https://m.naver.com/" -H "x-creator-hub-sid: clip" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    hcode=$(jq -r '.header.code // empty' <<<"$body" 2>/dev/null || true)
    err=$(jq -r '.body.card.content.error.errorCode // empty' <<<"$body" 2>/dev/null || true)
    if [[ "$err" == "COUNTRY_LOCK" ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$hcode" == "0" && -z "$err" ]]; then
        write_media_res "$out" "yes" "KR" ""
    else
        write_media_res "$out" "bad" "" ""
    fi
}

# GB & EU Regional Checks
# Repaired BBC iPlayer check (supports CMAF vs-cmaf-push-uk as well as legacy vs-hls-push-uk)
probe_reg_bbc() {
    local stack="$1" out="$2"
    local body
    body=$(curl_s "$stack" "https://open.live.bbc.co.uk/mediaselector/6/select/version/2.0/mediaset/pc/vpid/bbc_one_london/format/json/jsfunc/JS_callbacks0" \
        -sSL --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$body" == *"geolocation"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$body" =~ vs-(cmaf|hls)-push-uk|ak-uk-live|limelight-uk-live ]]; then
        write_media_res "$out" "yes" "GB" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_itvx() {
    local stack="$1" out="$2"
    local body
    body=$(curl_s "$stack" "https://magni.itv.com/playlist/itvonline/ITV/10_4782_0001.001" \
        -sSL --max-time 8 -A "$UA_CHROME" \
        -H "Accept: application/vnd.itv.vod.playlist.v2+json" \
        -H "Content-Type: application/json" \
        -H "Origin: https://www.itv.com" -H "Referer: https://www.itv.com/" \
        --data-raw '{"user":{"entitlements":[]},"device":{"manufacturer":"Chrome","model":"136.0.0.0","os":{"name":"Windows","version":"10","type":"desktop"}},"client":{"version":"4.1","id":"browser","supportsAdPods":true,"service":"itv.x","appversion":"2.237.0"},"variantAvailability":{"player":"dash","featureset":{"min":["mpeg-dash","widevine","outband-webvtt","hd","single-track"],"max":["mpeg-dash","widevine","outband-webvtt","hd","single-track"]},"platformTag":"dotcom"}}' 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "${body,,}" == *"outside of allowed geographic"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$body" == *'"Playlist"'* ]]; then
        write_media_res "$out" "yes" "GB" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_channel4() {
    local stack="$1" out="$2"
    local code
    code=$(curl_s "$stack" "https://www.channel4.com/simulcast/channels/C4" -sL -o /dev/null --max-time 8 -A "$UA_CHROME" -w '%{http_code}' 2>/dev/null || true)
    case "$code" in
        "200") write_media_res "$out" "yes" "GB" "" ;;
        "403"|"451") write_media_res "$out" "no" "" "" ;;
        *) [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" "" ;;
    esac
}

probe_reg_zdf() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "api.zdf.de")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local ptmd m3u8 code
    ptmd=$(curl_s "$stack" "https://api.zdf.de/tmd/2/ngplayer_2_5/live/ptmd/247onAir-201" \
        -sS --max-time 8 -A "$UA_CHROME" \
        -H "Api-Auth: Bearer 20c238b5345eb428d01ae5c748c5076f033dfcc7" 2>/dev/null || true)
    if [[ -z "$ptmd" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    if [[ "$ptmd" == *"notAllowed"* ]]; then
        write_media_res "$out" "no" "" ""
        return
    fi
    m3u8=$(jq -r '.. | .uri? // empty' <<<"$ptmd" 2>/dev/null | grep '/de/.*\.m3u8' | head -n 1 || true)
    [[ -z "$m3u8" ]] && m3u8=$(jq -r '.. | .uri? // empty' <<<"$ptmd" 2>/dev/null | grep '\.m3u8' | head -n 1 || true)
    if [[ -z "$m3u8" ]]; then
        write_media_res "$out" "bad" "" ""
        return
    fi
    code=$(curl_s "$stack" "$m3u8" -sSL -o /dev/null --max-time 6 -A "$UA_CHROME" -w '%{http_code}' 2>/dev/null || true)
    case "$code" in
        "200") write_media_res "$out" "yes" "DE" "" ;;
        "403"|"451") write_media_res "$out" "no" "" "" ;;
        *) [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" "" ;;
    esac
}

probe_reg_molotov() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "fapi.molotov.tv")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local body res
    body=$(curl_s "$stack" "https://fapi.molotov.tv/v1/open-europe/is-france" -sS --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    res=$(jq -r 'if .is_france == null then "" else (.is_france|tostring) end' <<<"$body" 2>/dev/null || true)
    case "$res" in
        "true") write_media_res "$out" "yes" "FR" "" ;;
        "false") write_media_res "$out" "no" "" "" ;;
        *) [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" "" ;;
    esac
}

probe_reg_skyshowtime() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "www.skyshowtime.com")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local resp meta code="" url="" body reg
    resp=$(curl_s "$stack" "https://www.skyshowtime.com/" -sSL --compressed --max-time 8 -A "$UA_CHROME" \
        -w "\n_META_:%{http_code}|%{url_effective}" 2>/dev/null || true)
    meta=$(printf '%s\n' "$resp" | grep '^_META_:' | tail -n 1 | tr -d '\r' || true)
    if [[ "$meta" =~ ^_META_:([0-9]+)\|(.*)$ ]]; then
        code="${BASH_REMATCH[1]}"
        url="${BASH_REMATCH[2]}"
    fi
    body=$(printf '%s' "$resp" | sed '/^_META_:/d')
    reg=$(printf '%s' "$body" | grep -oE '"territory":"[A-Z]{2}"' | head -n 1 | cut -d'"' -f4 || true)
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$url" == *"where-can-i-stream"* || "$code" == "403" || "$code" == "451" || -z "$reg" || "$reg" == "XX" ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$code" == "200" ]]; then
        write_media_res "$out" "yes" "$reg" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

# Additional Verified Regional Probes (UK Sky/NOW, Channel 5, Discovery+, Pluto TV, US, JP, TW, HK, KR, EU, AU/NZ)
probe_reg_sky_uk() {
    local stack="$1" out="$2"
    local body st reg
    body=$(curl_s "$stack" "https://ovp.nowtv.com/ls/localisation" -sS --max-time 8 -A "$UA_CHROME" \
        -H "x-skyott-appnamespace: NOWUK" \
        -H "x-skyott-proposition: NOWOTT" \
        -H "x-skyott-provider: NOWTV" \
        -H "x-skyott-territory: GB" \
        -H "x-skyott-device: COMPUTER" \
        -H "x-skyott-platform: PC" \
        -H "x-skyott-language: en" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    st=$(jq -r '.territoryAvailabilityStatus // empty' <<<"$body" 2>/dev/null || true)
    reg=$(jq -r '.headers."x-skyott-activeterritory" // empty' <<<"$body" 2>/dev/null || true)
    if [[ "$st" == "AVAILABLE" ]]; then
        [[ -z "$reg" || "$reg" == "XX" ]] && reg="GB"
        write_media_res "$out" "yes" "$reg" ""
    elif [[ "$st" == "UNAVAILABLE" ]]; then
        write_media_res "$out" "no" "" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_channel5() {
    local stack="$1" out="$2"
    local res code url
    res=$(curl_s "$stack" "https://www.channel5.com/api/fe-config" -sL -o /dev/null --max-time 8 -A "$UA_CHROME" -w '%{http_code}|%{url_effective}' 2>/dev/null || true)
    code="${res%%|*}"; url="${res#*|}"
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$url" == *"geo-restriction"* || "$code" == "403" || "$code" == "451" ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$code" == "200" ]]; then
        write_media_res "$out" "yes" "GB" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_discovery() {
    local stack="$1" out="$2"
    local body realm cc
    body=$(curl_s "$stack" "https://global-prod.disco-api.com/bootstrapInfo" -sS --max-time 8 -A "$UA_CHROME" \
        -H "origin: https://www.discoveryplus.com" -H "referer: https://www.discoveryplus.com/" \
        -H "x-disco-client: WEB:UNKNOWN:dplus_us:2.46.0" \
        -H "x-disco-params: bid=dplus,hn=www.discoveryplus.com" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    realm=$(jq -r '.data.attributes.realm // empty' <<<"$body" 2>/dev/null || true)
    cc=$(jq -r '.data.attributes.mainTerritoryCode // empty' <<<"$body" 2>/dev/null | tr '[:lower:]' '[:upper:]')
    if [[ "$realm" == "dplusapac" || -z "$cc" ]]; then
        write_media_res "$out" "no" "" ""
    else
        write_media_res "$out" "yes" "$cc" ""
    fi
}

probe_reg_plutotv() {
    local stack="$1" out="$2"
    local res code url seg
    res=$(curl_s "$stack" "https://pluto.tv/" -sL -o /dev/null --max-time 8 -A "$UA_CHROME" -w '%{http_code}|%{url_effective}' 2>/dev/null || true)
    code="${res%%|*}"; url="${res#*|}"
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$url" == *"plutotv-is-not-available"* || "$code" == "403" || "$code" == "451" ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$code" == "200" ]]; then
        seg=$(awk -F'/' '{print toupper($4)}' <<<"$url")
        [[ "$seg" == "GB_IE" ]] && seg="GB"
        [[ "$seg" == "GSA" ]] && seg="DE"
        [[ "$seg" == "LATAM" ]] && seg="MX"
        [[ ${#seg} -ne 2 ]] && seg="US"
        write_media_res "$out" "yes" "$seg" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_amcplus() {
    local stack="$1" out="$2"
    local res code url
    res=$(curl_s "$stack" "https://www.amcplus.com/" -sL -o /dev/null --max-time 8 -A "$UA_CHROME" -w '%{http_code}|%{url_effective}' 2>/dev/null || true)
    code="${res%%|*}"; url="${res#*|}"
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$url" == *"geographic-restriction"* || "$code" == "403" || "$code" == "451" ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$code" == "200" ]]; then
        write_media_res "$out" "yes" "US" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_philo() {
    local stack="$1" out="$2"
    local body st cc
    body=$(curl_s "$stack" "https://content-us-east-2-fastly-b.www.philo.com/geo" -sS --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    st=$(jq -r '.status // empty' <<<"$body" 2>/dev/null || true)
    cc=$(jq -r '.country // empty' <<<"$body" 2>/dev/null || true)
    case "$st" in
        "SUCCESS") write_media_res "$out" "yes" "${cc:-US}" "" ;;
        "FAIL")    write_media_res "$out" "no" "" "" ;;
        *)         write_media_res "$out" "bad" "" "" ;;
    esac
}

probe_reg_britbox() {
    local stack="$1" out="$2"
    local res code url seg
    res=$(curl_s "$stack" "https://www.britbox.com/" -sL -o /dev/null --max-time 8 -A "$UA_CHROME" -w '%{http_code}|%{url_effective}' 2>/dev/null || true)
    code="${res%%|*}"; url="${res#*|}"
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$url" =~ locationnotsupported|locationnotvalidated|britbox\.co\.uk || "$code" == "403" ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$code" == "200" ]]; then
        seg=$(awk -F'/' '{print toupper($4)}' <<<"$url")
        [[ ${#seg} -ne 2 ]] && seg="US"
        write_media_res "$out" "yes" "$seg" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_lemino() {
    local stack="$1" out="$2"
    local code
    code=$(curl_s "$stack" "https://if.lemino.docomo.ne.jp/v1/user/delivery/watch/ready" -sL -o /dev/null --max-time 8 -A "$UA_CHROME" \
        -w '%{http_code}' -H "content-type: application/json" -H "origin: https://lemino.docomo.ne.jp" -H "referer: https://lemino.docomo.ne.jp/" \
        -H "x-service-token: f365771afd91452fa279863f240c233d" -H "x-trace-id: 556db33f-d739-4a82-84df-dd509a8aa179" \
        --data-raw '{"inflow_flows":[null,"crid://plala.iptvf.jp/group/b100ce3"],"play_type":1,"key_download_only":null,"quality":null,"groupcast":null,"avail_status":"1","terminal_type":3,"test_account":0,"content_list":[{"kind":"main","service_id":null,"cid":"00lm78dz30","lid":"a0lsa6kum1","crid":"crid://plala.iptvf.jp/vod/0000000000_00lm78dymn","preview":0,"trailer":0,"auto_play":0,"stop_position":0}]}' 2>/dev/null || true)
    case "$code" in
        "200") write_media_res "$out" "yes" "JP" "" ;;
        "403"|"451") write_media_res "$out" "no" "" "" ;;
        *) [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" "" ;;
    esac
}

probe_reg_fod() {
    local stack="$1" out="$2"
    local body
    body=$(curl_s "$stack" "https://geocontrol1.stream.ne.jp/fod-geo/check.xml?time=1624504256" -sS --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$body" == *'TYPE="true"'* ]]; then
        write_media_res "$out" "yes" "JP" ""
    elif [[ "$body" == *'TYPE="false"'* ]]; then
        write_media_res "$out" "no" "" ""
    else
        write_media_res "$out" "bad" "" ""
    fi
}

probe_reg_telasa() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "www.telasa.jp")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local wcode body
    wcode=$(curl_s "$stack" "https://www.telasa.jp/" -sSL -o /dev/null --max-time 8 -A "$UA_CHROME" -w '%{http_code}' 2>/dev/null || true)
    if [[ -z "$wcode" || "$wcode" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    elif [[ "$wcode" == "403" || "$wcode" == "451" || "$wcode" != "200" ]]; then
        write_media_res "$out" "no" "" ""
        return
    fi
    body=$(curl_s "$stack" "https://api-videopass-anon.kddi-video.com/v1/playback/system_status" \
        -sS --max-time 8 -A "$UA_CHROME" -H "X-Device-ID: d36f8e6b-e344-4f5e-9a55-90aeb3403799" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        write_media_res "$out" "bad" "" ""
    elif [[ "$body" == *"IPLocationNotAllowed"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$body" == *'"type":"OK"'* ]]; then
        write_media_res "$out" "yes" "JP" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_dmm() {
    local stack="$1" out="$2"
    local res code url
    res=$(curl_s "$stack" "https://www.dmm.co.jp/" -sL -o /dev/null --max-time 8 -A "$UA_CHROME" -w '%{http_code}|%{url_effective}' 2>/dev/null || true)
    code="${res%%|*}"; url="${res#*|}"
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$url" == *"/en/"* || "$url" == *"foreign"* || "$code" == "403" ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$code" == "200" ]]; then
        write_media_res "$out" "yes" "JP" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_myvideo() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "www.myvideo.net.tw")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local res code url
    res=$(curl_s "$stack" "https://www.myvideo.net.tw/login.do" -sL -o /dev/null --max-time 8 -A "$UA_CHROME" -w '%{http_code}|%{url_effective}' 2>/dev/null || true)
    code="${res%%|*}"; url="${res#*|}"
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "${url,,}" =~ serviceareablock|outside-service-area || "$code" == "403" || "$code" == "451" ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$code" == "200" ]]; then
        write_media_res "$out" "yes" "TW" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_nowtv() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "webtvapi.now.com")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local body code
    body=$(curl_s "$stack" "https://webtvapi.now.com/10/7/getLiveURL" -sS --max-time 8 -A "$UA_CHROME" \
        -X POST -H "Content-Type: application/json" -H "Origin: https://nowplayer.now.com" -H "Referer: https://nowplayer.now.com/" \
        --data-raw '{"contentId":"630","contentType":"Channel","pin":"","deviceName":"Browser","deviceId":"w-678913af-3998-3998-3998-39983998","deviceType":"WEB","callerReferenceNo":"20261223151500"}' 2>/dev/null || true)
    code=$(jq -r '.responseCode // empty' <<<"$body" 2>/dev/null || true)
    case "$code" in
        "SUCCESS"|"NEED_SUB"|"NOT_LOGIN") write_media_res "$out" "yes" "HK" "" ;;
        "GEO_CHECK_FAIL")                 write_media_res "$out" "no" "" "" ;;
        *) [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" "" ;;
    esac
}

probe_reg_tvbanywhere() {
    local stack="$1" out="$2"
    local body allow cc
    body=$(curl_s "$stack" "https://uapisfm.tvbanywhere.com.sg/geoip/check/platform/android" -sS --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    allow=$(jq -r 'if .allow_in_this_country == null then "" else (.allow_in_this_country|tostring) end' <<<"$body" 2>/dev/null || true)
    cc=$(jq -r '.country // empty' <<<"$body" 2>/dev/null || true)
    case "$allow" in
        "true")  write_media_res "$out" "yes" "$cc" "" ;;
        "false") write_media_res "$out" "no" "" "" ;;
        *)       write_media_res "$out" "bad" "" "" ;;
    esac
}

probe_reg_tving() {
    local stack="$1" out="$2"
    local body
    body=$(curl_s "$stack" "https://api.tving.com/v2a/media/stream/info?apiKey=1e7952d0917d6aab1f0293a063697610&mediaCode=RV60891248" \
        -sSL --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "${body,,}" == *"available in south korea"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$body" == *"vod_type"* ]]; then
        write_media_res "$out" "yes" "KR" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_kbs() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "cfpwwwapi.kbs.co.kr")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local body ret surl
    body=$(curl_s "$stack" "https://cfpwwwapi.kbs.co.kr/api/v1/landing/live/channel_code/11" -sS --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    ret=$(jq -r '.ret // empty' <<<"$body" 2>/dev/null || true)
    surl=$(jq -r '.channel_item[0].service_url // empty' <<<"$body" 2>/dev/null || true)
    if [[ "$surl" == http* ]]; then
        write_media_res "$out" "yes" "KR" ""
    elif [[ "$ret" == "0" ]]; then
        write_media_res "$out" "no" "" ""
    else
        write_media_res "$out" "bad" "" ""
    fi
}

probe_reg_soop() {
    local stack="$1" out="$2"
    local res code url
    res=$(curl_s "$stack" "https://vod.sooplive.co.kr/player/97464151" -sL -o /dev/null --max-time 8 -A "$UA_CHROME" -w '%{http_code}|%{url_effective}' 2>/dev/null || true)
    code="${res%%|*}"; url="${res#*|}"
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$url" == *"sooplive.com"* || "$code" == "403" ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$url" == *"sooplive.co.kr"* && "$code" == "200" ]]; then
        write_media_res "$out" "yes" "KR" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_joyn() {
    local stack="$1" out="$2"
    local auth_resp tok body
    auth_resp=$(curl_s "$stack" "https://auth.joyn.de/auth/anonymous" -sS --max-time 6 -A "$UA_CHROME" \
        -X POST -H "Content-Type: application/json" \
        -d '{"client_id":"b74b9f27-a994-4c45-b7eb-5b81b1c856e7","client_name":"web","anon_device_id":"b74b9f27-a994-4c45-b7eb-5b81b1c856e7"}' 2>/dev/null || true)
    tok=$(jq -r '.access_token // empty' <<<"$auth_resp" 2>/dev/null || true)
    if [[ -z "$tok" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    body=$(curl_s "$stack" "https://api.joyn.de/content/entitlement-token" -sS --max-time 6 -A "$UA_CHROME" \
        -H "x-api-key: 36lp1t4wto5uu2i2nk57ywy9on1ns5yg" -H "content-type: application/json" \
        -H "authorization: Bearer ${tok}" -d '{"content_id":"daserste-de-hd","content_type":"LIVE"}' 2>/dev/null || true)
    if [[ "$body" == *"ENT_AssetNotAvailableInCountry"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$body" == *"entitlement_token"* ]]; then
        write_media_res "$out" "yes" "DE" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_sky_de() {
    local stack="$1" out="$2"
    local body
    body=$(curl_s "$stack" "https://edge.api.brightcove.com/playback/v1/accounts/1050888051001/videos/6247131490001" \
        -sS --max-time 8 -A "$UA_CHROME" -H "Origin: https://www.sky.de" \
        -H "Accept: application/json;pk=BCpkADawqM0OXCLe4eIkpyuir8Ssf3kIQAM62a1KMa4-1_vTOWQIxoHHD4-oL-dPmlp-rLoS-WIAcaAMKuZVMR57QY4uLAmP4Ov3V416hHbqr0GNNtzVXamJ6d4-rA3Xi98W-8wtypdEyjGEZNepUCt3D7UdMthbsG-Ean3V4cafT4nZX03st5HlyK1chp51SfA-vKcAOhHZ4_Oa9TTN61tEH6YqML9PWGyKrbuN5myICcGsFzP3R2aOF8c5rPCHT2ZAiG7MoavHx8WMjhfB0QdBr2fphX24CSpUKlcjEnQJnBiA1AdLg9iyReWrAdQylX4Eyhw5OwKiCGJznfgY6BDtbUmeq1I9r9RfmhP5bfxVGjILSEFZgXbMqGOvYdrdare0aW2fTCxeHdHt0vyKOWTC6CS1lrGJF2sFPKn1T1csjVR8s4MODqCBY1PTbHY4A9aZ-2MDJUVJDkOK52hGej6aXE5b9N9_xOT2B9wbXL1B1ZB4JLjeAdBuVtaUOJ44N0aCd8Ns0o02E1APxucQqrjnEociLFNB0Bobe1nkGt3PS74IQcs-eBvWYSpolldMH6TKLu8JqgdnM4WIp3FZtTWJRADgAmvF9tVDUG9pcJoRx_CZ4im-rn-AzN3FeOQrM4rTlU3Q8YhSmyEIoxYYqsFDwbFlhsAcvqQkgaElYtuciCL5i3U8N4W9rIhPhQJzsPafmLdWxBP_FXicyek25GHFdQzCiT8nf1o860Jv2cHQ4xUNcnP-9blIkLy9JmuB2RgUXOHzWsrLGGW6hq9wLUtqwEoxcEAAcNJgmoC0k8HE-Ga-NHXng6EFWnqiOg_mZ_MDd7gmHrrKLkQV" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "$body" == *"CLIENT_GEO"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$body" == *"account_id"* ]]; then
        write_media_res "$out" "yes" "DE" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_canalplus() {
    local stack="$1" out="$2"
    local res code url
    res=$(curl_s "$stack" "https://boutique-tunnel.canalplus.com/" -sL -o /dev/null --max-time 8 -A "$UA_CHROME" -w '%{http_code}|%{url_effective}' 2>/dev/null || true)
    code="${res%%|*}"; url="${res#*|}"
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "${url,,}" =~ othercountry|other-country-blocking || "$code" == "403" ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$code" == "200" ]]; then
        write_media_res "$out" "yes" "FR" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_arte() {
    local stack="$1" out="$2"
    local body n_streams
    body=$(curl_s "$stack" "https://api.arte.tv/api/player/v2/config/de/LIVE" -sS --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    n_streams=$(jq -r '(.data.attributes.streams // []) | length' <<<"$body" 2>/dev/null || echo "0")
    if [[ "$n_streams" =~ ^[1-9] ]]; then
        write_media_res "$out" "yes" "EU" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_raiplay() {
    local stack="$1" out="$2"
    local body
    body=$(curl_s "$stack" "https://mediapolisvod.rai.it/relinker/relinkerServlet.htm?cont=VxXwi7UcqjApssSlashbjsAghviAeeqqEEqualeeqqEEqual&output=64" \
        -sS --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "${body,,}" == *"video_no_available"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$body" == *"<Mediapolis"* ]]; then
        write_media_res "$out" "yes" "IT" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_binge() {
    local stack="$1" out="$2"
    if [[ "$stack" == "6" && -z "$(resolve_aaaa "startup.core.indazn.com")" ]]; then
        write_media_res "$out" "noipv6" "" ""
        return
    fi
    local resp code="" body allowed cc
    resp=$(curl_s "$stack" "https://startup.core.indazn.com/v1/main/web?Platform=web&LandingPageKey=generic&Languages=en-AU&Brand=binge" \
        --http1.1 -sS --max-time 8 -A "$UA_CHROME" \
        -H "Accept: application/json" -H "Origin: https://binge.com.au" -H "Referer: https://binge.com.au/" \
        -H "X-BRAND: binge" -H "x-dazn-marco: true" \
        -w "\n_CODE_:%{http_code}" 2>/dev/null || true)
    code=$(printf '%s\n' "$resp" | sed -n 's/^_CODE_:\([0-9]*\).*/\1/p' | tail -n 1)
    body=$(printf '%s' "$resp" | sed '/^_CODE_:/d')
    if [[ -z "$code" || "$code" == "000" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    allowed=$(jq -r 'if .Region.isAllowed == null then "" else (.Region.isAllowed|tostring) end' <<<"$body" 2>/dev/null || true)
    cc=$(jq -r '.Region.GeolocatedCountry // .Region.Country // empty' <<<"$body" 2>/dev/null | tr '[:lower:]' '[:upper:]')
    if [[ "$allowed" == "true" ]]; then
        write_media_res "$out" "yes" "${cc:-AU}" ""
    elif [[ "$allowed" == "false" || "$code" == "403" || "$code" == "451" || "$body" == *"132986"* ]]; then
        write_media_res "$out" "no" "" ""
    else
        write_media_res "$out" "bad" "" ""
    fi
}

probe_reg_sbs() {
    local stack="$1" out="$2"
    local body cc
    body=$(curl_s "$stack" "https://www.sbs.com.au/api/v3/network?context=odwebsite" -sS --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    cc=$(jq -r '.get.response.country_code // empty' <<<"$body" 2>/dev/null || true)
    if [[ "$cc" == "AU" ]]; then
        write_media_res "$out" "yes" "AU" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_abciview() {
    local stack="$1" out="$2"
    local body playable
    body=$(curl_s "$stack" "https://api.iview.abc.net.au/v2/show/abc-kids-live-stream/video/LS1604H001S00?embed=highlightVideo,selectedSeries" \
        -sS --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    playable=$(jq -r 'if ._embedded.selectedVideo.playable == null then (.playable // "") else ._embedded.selectedVideo.playable end | tostring' <<<"$body" 2>/dev/null || true)
    if [[ "${body,,}" == *"unavailable outside australia"* || "$playable" == "false" ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "$playable" == "true" ]]; then
        write_media_res "$out" "yes" "AU" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_9now() {
    local stack="$1" out="$2"
    local body
    body=$(curl_s "$stack" "https://login.nine.com.au" -sSL --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
    elif [[ "${body,,}" == *"geoblock"* ]]; then
        write_media_res "$out" "no" "" ""
    elif [[ "${body,,}" == *"log in to"* ]]; then
        write_media_res "$out" "yes" "AU" ""
    else
        write_media_res "$out" "no" "" ""
    fi
}

probe_reg_10play() {
    local stack="$1" out="$2"
    local body allow
    body=$(curl_s "$stack" "https://e410fasadvz.global.ssl.fastly.net/geo" -sSL --max-time 8 -A "$UA_CHROME" 2>/dev/null || true)
    if [[ -z "$body" ]]; then
        [[ "$stack" == "6" ]] && write_media_res "$out" "noipv6" "" "" || write_media_res "$out" "bad" "" ""
        return
    fi
    allow=$(jq -r 'if .allow == null then "" else (.allow|tostring) end' <<<"$body" 2>/dev/null || true)
    case "$allow" in
        "true")  write_media_res "$out" "yes" "AU" "" ;;
        "false") write_media_res "$out" "no" "" "" ;;
        *)       write_media_res "$out" "bad" "" "" ;;
    esac
}

# Map ISO-2 country code to Smart Regional Unlock Suite
resolve_region_suite() {
    local cc="${1^^}"
    if [[ "$REGION_OPT" != "auto" ]]; then
        case "${REGION_OPT,,}" in
            none|off|skip) echo "NONE" ;;
            us|na|ca) echo "US" ;;
            jp) echo "JP" ;;
            tw) echo "TW" ;;
            hk|mo) echo "HK" ;;
            sg|sea|my|th|id|vn|ph) echo "SG" ;;
            kr) echo "KR" ;;
            gb|uk) echo "GB" ;;
            de|fr|eu|nl|it|es|ch|at|se) echo "EU_${cc:-DE}" ;;
            au|nz|oce) echo "AU" ;;
            cn) echo "CN" ;;
            *) echo "US" ;;
        esac
        return
    fi

    case "$cc" in
        US|CA|MX) echo "US" ;;
        JP) echo "JP" ;;
        TW) echo "TW" ;;
        HK|MO) echo "HK" ;;
        SG|MY|TH|ID|VN|PH) echo "SG" ;;
        KR) echo "KR" ;;
        GB) echo "GB" ;;
        DE|AT|CH) echo "EU_DE" ;;
        FR|BE|LU) echo "EU_FR" ;;
        NL|IT|ES|PT|SE|NO|FI|DK|IE|PL|CZ|RO|HU|BG|GR|UA) echo "EU_GEN" ;;
        AU|NZ) echo "AU" ;;
        CN) echo "CN" ;;
        *) echo "GEN" ;;
    esac
}

run_regional_suite() {
    local stack="$1" suite="$2" dir="$3"
    REG_KEYS=()
    REG_LABELS=()
    REG_SUITE_TITLE=""

    reg_domain_for_key() {
        case "$1" in
            hbomax)    echo "www.max.com" ;;
            hulu_us)   echo "www.hulu.com" ;;
            peacock)   echo "www.peacocktv.com" ;;
            paramount) echo "www.paramountplus.com" ;;
            discovery) echo "global-prod.disco-api.com" ;;
            amcplus)   echo "www.amcplus.com" ;;
            sling)     echo "www.sling.com" ;;
            fubo)      echo "api.fubo.tv" ;;
            tubi)      echo "tubitv.com" ;;
            plutotv)   echo "pluto.tv" ;;
            philo)     echo "www.philo.com" ;;
            britbox)   echo "www.britbox.com" ;;
            abema)     echo "api.abema.io" ;;
            dmmtv)     echo "api.beacon.dmm.com" ;;
            dmm)       echo "www.dmm.co.jp" ;;
            hulujp)    echo "id.hulu.jp" ;;
            tver)      echo "playback.api.streaks.jp" ;;
            lemino)    echo "if.lemino.docomo.ne.jp" ;;
            fod)       echo "geocontrol1.stream.ne.jp" ;;
            telasa)    echo "www.telasa.jp" ;;
            niconico)  echo "www.nicovideo.jp" ;;
            radiko)    echo "radiko.jp" ;;
            rakutenjp) echo "api-live.tv.rakuten.co.jp" ;;
            bilitw|bilihk|bilicn) echo "api.bilibili.com" ;;
            kktv)      echo "api.kktv.me" ;;
            litv)      echo "www.litv.tv" ;;
            myvideo)   echo "www.myvideo.net.tw" ;;
            hami)      echo "hamivideo.hinet.net" ;;
            fgtv)      echo "api2.4gtv.tv" ;;
            catchplay) echo "sunapi.catchplay.com" ;;
            iqiyi)     echo "www.iq.com" ;;
            viucom)    echo "www.viu.com" ;;
            viutv)     echo "api.viu.now.com" ;;
            mytvsuper) echo "www.mytvsuper.com" ;;
            nowtv)     echo "webtvapi.now.com" ;;
            tvbany)    echo "uapisfm.tvbanywhere.com.sg" ;;
            bglobal)   echo "api.bilibili.tv" ;;
            mewatch)   echo "cdn.mewatch.sg" ;;
            wavve)     echo "apis.wavve.com" ;;
            tving)     echo "api.tving.com" ;;
            kbs)       echo "cfpwwwapi.kbs.co.kr" ;;
            navertv)   echo "creatorhub-api.naver.com" ;;
            soop)      echo "vod.sooplive.co.kr" ;;
            bbc)       echo "open.live.bbc.co.uk" ;;
            itvx)      echo "magni.itv.com" ;;
            channel4)  echo "www.channel4.com" ;;
            channel5)  echo "www.channel5.com" ;;
            skyuk)     echo "ovp.nowtv.com" ;;
            zdf)       echo "api.zdf.de" ;;
            joyn)      echo "api.joyn.de" ;;
            skyde)     echo "sky.de" ;;
            arte)      echo "api.arte.tv" ;;
            skyshow)   echo "www.skyshowtime.com" ;;
            canalplus) echo "boutique-tunnel.canalplus.com" ;;
            molotov)   echo "fapi.molotov.tv" ;;
            raiplay)   echo "mediapolisvod.rai.it" ;;
            binge)     echo "startup.core.indazn.com" ;;
            sbs)       echo "www.sbs.com.au" ;;
            abciview)  echo "api.iview.abc.net.au" ;;
            ninenow)   echo "login.nine.com.au" ;;
            tenplay)   echo "10play.com.au" ;;
            *)         echo "" ;;
        esac
    }

    add_reg_item() {
        local k="$1" lbl="$2" fn="$3"
        local dom
        dom=$(reg_domain_for_key "$k")
        REG_KEYS+=("$k")
        REG_LABELS+=("$lbl")
        (
            "$fn" "$stack" "$dir/reg_$k"
            if [[ -n "$dom" && -f "$dir/reg_$k" ]]; then
                local st reg mth ext
                IFS='|' read -r st reg mth ext <"$dir/reg_$k"
                if [[ -z "$mth" && "$st" =~ ^(yes|org|web|app|idc|limited|cn|noprem)$ ]]; then
                    mth=$(check_dns_unlock_method "$dom")
                    write_media_res "$dir/reg_$k" "$st" "$reg" "$mth" "$ext"
                fi
            fi
        ) &
    }

    case "$suite" in
        NONE)
            return 0 ;;
        US)
            [[ "$LANG_CODE" == "en" ]] && REG_SUITE_TITLE="North America (US/CA)" || REG_SUITE_TITLE="北美区 (US/CA)"
            add_reg_item "hbomax" "HBO Max" probe_reg_hbomax
            add_reg_item "hulu_us" "Hulu" probe_reg_hulu_us
            add_reg_item "peacock" "Peacock" probe_reg_peacock
            add_reg_item "paramount" "Paramnt+" probe_reg_paramount
            add_reg_item "discovery" "Discover" probe_reg_discovery
            add_reg_item "amcplus" "AMC+" probe_reg_amcplus
            add_reg_item "sling" "Sling TV" probe_reg_sling
            add_reg_item "fubo" "Fubo TV" probe_reg_fubo
            add_reg_item "tubi" "Tubi TV" probe_reg_tubi
            add_reg_item "plutotv" "Pluto TV" probe_reg_plutotv
            add_reg_item "philo" "Philo" probe_reg_philo
            add_reg_item "britbox" "BritBox" probe_reg_britbox
            ;;
        JP)
            [[ "$LANG_CODE" == "en" ]] && REG_SUITE_TITLE="Japan (JP)" || REG_SUITE_TITLE="日本区 (JP)"
            add_reg_item "abema" "AbemaTV" probe_reg_abema
            add_reg_item "dmmtv" "DMM TV" probe_reg_dmmtv
            add_reg_item "dmm" "DMM" probe_reg_dmm
            add_reg_item "hulujp" "Hulu JP" probe_reg_hulujp
            add_reg_item "tver" "TVer" probe_reg_tver
            add_reg_item "lemino" "Lemino" probe_reg_lemino
            add_reg_item "fod" "FOD" probe_reg_fod
            add_reg_item "telasa" "Telasa" probe_reg_telasa
            add_reg_item "niconico" "Niconico" probe_reg_niconico
            add_reg_item "radiko" "Radiko" probe_reg_radiko
            add_reg_item "rakutenjp" "Rakuten" probe_reg_rakuten_jp
            ;;
        TW)
            [[ "$LANG_CODE" == "en" ]] && REG_SUITE_TITLE="Taiwan (TW)" || REG_SUITE_TITLE="台湾区 (TW)"
            add_reg_item "bilitw" "BiliTW" probe_reg_bili_tw
            add_reg_item "kktv" "KKTV" probe_reg_kktv
            add_reg_item "litv" "LiTV" probe_reg_litv
            add_reg_item "myvideo" "MyVideo" probe_reg_myvideo
            add_reg_item "hami" "HamiVid" probe_reg_hami
            add_reg_item "fgtv" "4GTV" probe_reg_4gtv
            add_reg_item "catchplay" "CatchPly" probe_reg_catchplay
            add_reg_item "hbomax" "HBO Max" probe_reg_hbomax
            add_reg_item "iqiyi" "iQIYI" probe_reg_iqiyi
            ;;
        HK)
            [[ "$LANG_CODE" == "en" ]] && REG_SUITE_TITLE="Hong Kong / Macau (HK/MO)" || REG_SUITE_TITLE="港澳区 (HK/MO)"
            add_reg_item "bilihk" "BiliHK" probe_reg_bili_hkmctw
            add_reg_item "viucom" "Viu.com" probe_reg_viucom
            add_reg_item "viutv" "Viu.TV" probe_reg_viutv
            add_reg_item "mytvsuper" "MyTVSupr" probe_reg_mytvsuper
            add_reg_item "nowtv" "Now TV" probe_reg_nowtv
            add_reg_item "tvbany" "TVBAny+" probe_reg_tvbanywhere
            add_reg_item "hbomax" "HBO Max" probe_reg_hbomax
            add_reg_item "iqiyi" "iQIYI" probe_reg_iqiyi
            ;;
        SG)
            [[ "$LANG_CODE" == "en" ]] && REG_SUITE_TITLE="Southeast Asia (SG/SEA)" || REG_SUITE_TITLE="东南亚区 (SG/SEA)"
            add_reg_item "bglobal" "B-Global" probe_reg_bglobal
            add_reg_item "mewatch" "MeWatch" probe_reg_mewatch
            add_reg_item "viucom" "Viu.com" probe_reg_viucom
            add_reg_item "catchplay" "CatchPly" probe_reg_catchplay
            add_reg_item "tvbany" "TVBAny+" probe_reg_tvbanywhere
            add_reg_item "hbomax" "HBO Max" probe_reg_hbomax
            add_reg_item "iqiyi" "iQIYI" probe_reg_iqiyi
            add_reg_item "paramount" "Paramnt+" probe_reg_paramount
            ;;
        KR)
            [[ "$LANG_CODE" == "en" ]] && REG_SUITE_TITLE="South Korea (KR)" || REG_SUITE_TITLE="韩国区 (KR)"
            add_reg_item "wavve" "Wavve" probe_reg_wavve
            add_reg_item "tving" "Tving" probe_reg_tving
            add_reg_item "kbs" "KBS" probe_reg_kbs
            add_reg_item "navertv" "NaverTV" probe_reg_navertv
            add_reg_item "soop" "SOOP" probe_reg_soop
            add_reg_item "iqiyi" "iQIYI" probe_reg_iqiyi
            ;;
        GB)
            [[ "$LANG_CODE" == "en" ]] && REG_SUITE_TITLE="United Kingdom (GB)" || REG_SUITE_TITLE="英国区 (GB)"
            add_reg_item "bbc" "BBCiPlyr" probe_reg_bbc
            add_reg_item "itvx" "ITVX" probe_reg_itvx
            add_reg_item "channel4" "Channel4" probe_reg_channel4
            add_reg_item "channel5" "Channel5" probe_reg_channel5
            add_reg_item "skyuk" "Sky/NOW" probe_reg_sky_uk
            add_reg_item "discovery" "Discover" probe_reg_discovery
            add_reg_item "paramount" "Paramnt+" probe_reg_paramount
            add_reg_item "plutotv" "Pluto TV" probe_reg_plutotv
            ;;
        EU_DE)
            [[ "$LANG_CODE" == "en" ]] && REG_SUITE_TITLE="Europe / DACH (DE/AT/CH)" || REG_SUITE_TITLE="欧洲德语区 (DE/AT/CH)"
            add_reg_item "zdf" "ZDF" probe_reg_zdf
            add_reg_item "joyn" "Joyn" probe_reg_joyn
            add_reg_item "skyde" "Sky DE" probe_reg_sky_de
            add_reg_item "arte" "ARTE" probe_reg_arte
            add_reg_item "discovery" "Discover" probe_reg_discovery
            add_reg_item "paramount" "Paramnt+" probe_reg_paramount
            add_reg_item "hbomax" "HBO Max" probe_reg_hbomax
            add_reg_item "skyshow" "SkyShow" probe_reg_skyshowtime
            add_reg_item "plutotv" "Pluto TV" probe_reg_plutotv
            ;;
        EU_FR)
            [[ "$LANG_CODE" == "en" ]] && REG_SUITE_TITLE="Europe / France (FR)" || REG_SUITE_TITLE="欧洲法语区 (FR)"
            add_reg_item "canalplus" "Canal+" probe_reg_canalplus
            add_reg_item "molotov" "Molotov" probe_reg_molotov
            add_reg_item "arte" "ARTE" probe_reg_arte
            add_reg_item "discovery" "Discover" probe_reg_discovery
            add_reg_item "hbomax" "HBO Max" probe_reg_hbomax
            add_reg_item "paramount" "Paramnt+" probe_reg_paramount
            add_reg_item "plutotv" "Pluto TV" probe_reg_plutotv
            ;;
        EU_*)
            [[ "$LANG_CODE" == "en" ]] && REG_SUITE_TITLE="Europe (EU)" || REG_SUITE_TITLE="欧洲区 (EU)"
            add_reg_item "skyshow" "SkyShow" probe_reg_skyshowtime
            add_reg_item "hbomax" "HBO Max" probe_reg_hbomax
            add_reg_item "discovery" "Discover" probe_reg_discovery
            add_reg_item "arte" "ARTE" probe_reg_arte
            add_reg_item "raiplay" "RaiPlay" probe_reg_raiplay
            add_reg_item "paramount" "Paramnt+" probe_reg_paramount
            add_reg_item "plutotv" "Pluto TV" probe_reg_plutotv
            ;;
        AU)
            [[ "$LANG_CODE" == "en" ]] && REG_SUITE_TITLE="Oceania (AU/NZ)" || REG_SUITE_TITLE="大洋洲区 (AU/NZ)"
            add_reg_item "binge" "Binge" probe_reg_binge
            add_reg_item "sbs" "SBS AU" probe_reg_sbs
            add_reg_item "abciview" "ABCiView" probe_reg_abciview
            add_reg_item "ninenow" "9Now" probe_reg_9now
            add_reg_item "tenplay" "10 play" probe_reg_10play
            add_reg_item "britbox" "BritBox" probe_reg_britbox
            add_reg_item "paramount" "Paramnt+" probe_reg_paramount
            add_reg_item "hbomax" "HBO Max" probe_reg_hbomax
            add_reg_item "tvbany" "TVBAny+" probe_reg_tvbanywhere
            ;;
        CN)
            [[ "$LANG_CODE" == "en" ]] && REG_SUITE_TITLE="Mainland China (CN)" || REG_SUITE_TITLE="中国大陆区 (CN)"
            add_reg_item "bilicn" "BiliCN" probe_reg_bili_cn
            ;;
        *)
            [[ "$LANG_CODE" == "en" ]] && REG_SUITE_TITLE="International" || REG_SUITE_TITLE="通用跨区"
            add_reg_item "hbomax" "HBO Max" probe_reg_hbomax
            add_reg_item "discovery" "Discover" probe_reg_discovery
            add_reg_item "paramount" "Paramnt+" probe_reg_paramount
            add_reg_item "plutotv" "Pluto TV" probe_reg_plutotv
            add_reg_item "tvbany" "TVBAny+" probe_reg_tvbanywhere
            ;;
    esac
    wait
}

# ==============================================================================
# Stage 4: Mail Port 25 & Parallel DNSBL Blacklist Check
# ==============================================================================
DNSBL_SERVERS=(
    "zen.spamhaus.org"
    "bl.spamcop.net"
    "b.barracudacentral.org"
    "dnsbl.sorbs.net"
    "spam.dnsbl.sorbs.net"
    "cbl.abuseat.org"
    "dnsbl.dronebl.org"
    "psbl.surriel.com"
    "bl.blocklist.de"
    "dnsbl-1.uceprotect.net"
    "dnsbl-2.uceprotect.net"
    "dnsbl-3.uceprotect.net"
    "db.wpbl.info"
    "ix.dnsbl.manitu.net"
    "all.s5h.net"
    "bl.0spam.org"
    "rbl.interserver.net"
    "ubl.unsubscore.com"
    "dnsbl.spfbl.net"
    "bl.nordspam.com"
    "black.junkemailfilter.com"
    "truncate.gbudb.net"
    "rbl.efnetrbl.org"
    "tor.dan.me.uk"
    "bl.spameatingmonkey.net"
    "backscatter.spameatingmonkey.net"
    "dnsbl.justspam.org"
    "rbl.abuse.ro"
    "bl.mailspike.net"
    "z.mailspike.net"
    "bl.score.senderscore.com"
    "korea.services.net"
    "rbl.megarbl.net"
    "dnsbl.zapbl.net"
    "bl.suomispam.net"
    "bl.fmb.la"
)

MAIL_PROVIDERS=(
    "Gmail:gmail.com:gmail-smtp-in.l.google.com"
    "Outlook:outlook.com:outlook-com.olc.protection.outlook.com"
    "Yahoo:yahoo.com:mta5.am0.yahoodns.net"
    "Apple:icloud.com:mx01.mail.icloud.com"
    "Proton:proton.me:mail.protonmail.ch"
    "Fastmail:fastmail.com:in1-smtp.messagingengine.com"
    "GMX:gmx.com:mx00.emig.gmx.net"
    "MailRU:mail.ru:mxs.mail.ru"
    "QQ:qq.com:mx3.qq.com"
    "163:163.com:163mx01.mxmail.netease.com"
)

# Real non-intrusive ESMTP handshake via curl smtp:// (ephemeral source port, respects greet-pause, zero nc needed)
smtp_handshake() {
    local stack="$1" proto="$2" host="$3" port="$4" ehlo="$5"
    # Strictly validate host, port, and EHLO hostname to prevent URL/command injection
    if [[ ! "$port" =~ ^[0-9]+$ ]] || ((port < 1 || port > 65535)); then
        echo "block"
        return 0
    fi
    if ! [[ "$host" =~ ^[a-zA-Z0-9]([a-zA-Z0-9.-]*[a-zA-Z0-9])?$ ]] && ! is_valid_ipv6 "$host"; then
        echo "block"
        return 0
    fi
    if ! [[ "$ehlo" =~ ^[a-zA-Z0-9]([a-zA-Z0-9.-]*[a-zA-Z0-9])?$ ]]; then
        ehlo="mail-probe.example.org"
    fi

    local out_txt
    local url_host="$host"
    [[ "$host" == *:* ]] && url_host="[${host}]"
    out_txt=$(curl_s "$stack" "${proto}://${url_host}:${port}/${ehlo}" -v --connect-timeout 4 --max-time 6 -X "NOOP" 2>&1 || true)

    # Pure Bash /dev/tcp fallback if local curl lacks smtp protocol support (direct mode only)
    if [[ "$out_txt" == *"Protocol"*"not supported"* && -z "$RAW_PROXY" && "$proto" == "smtp" ]]; then
        out_txt=$(timeout 5 bash -c '
            host="$1"; port="$2"; ehlo="$3"
            exec 3<>"/dev/tcp/${host}/${port}" 2>/dev/null || exit 1
            IFS= read -r -t 3 b <&3 || true
            printf "< %s\n" "$b"
            printf "EHLO %s\r\nQUIT\r\n" "$ehlo" >&3
            while IFS= read -r -t 2 ln <&3; do
                printf "< %s\n" "$ln"
                [[ "$ln" =~ ^[245][0-9][0-9][[:space:]] ]] && break
            done
            exec 3>&-
        ' _ "$host" "$port" "$ehlo" 2>/dev/null || true)
    fi

    if [[ "$out_txt" =~ \<[[:space:]]250([-[:space:]]) ]]; then
        echo "ok"
    elif [[ "$out_txt" =~ \<[[:space:]](421|450|451|452|550|553|554)([-[:space:]]) ]]; then
        echo "reject"
    elif [[ "$out_txt" =~ \<[[:space:]]220([-[:space:]]) ]]; then
        echo "ok"
    elif [[ "${out_txt,,}" =~ (socks5|not\ allowed\ by\ ruleset|proxy\ CONNECT\ aborted|received\ HTTP\ code\ 403\ from\ proxy) ]]; then
        echo "proxy_deny"
    else
        echo "block"
    fi
}

probe_mail_and_dnsbl() {
    local stack="$1" ip="$2" ptr="$3" dir="$4"
    if [[ $SKIP_MAIL -eq 1 ]]; then
        echo "skip" >"$dir/mail_local"
        return 0
    fi

    local ehlo_host="mail-probe.example.org"
    if [[ -n "$ptr" && "$ptr" =~ ^[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$ ]]; then
        ehlo_host="${ptr%.}"
    fi

    # Record local :25 inbound listener status (informational only — NEVER blocks outbound testing!)
    if [[ -z "$RAW_PROXY" ]] && command -v ss >/dev/null 2>&1; then
        if ss -tln 2>/dev/null | grep -qE '(:25|\.25)[[:space:]]'; then
            echo "1" >"$dir/mail_listen"
        fi
    fi

    # 1. Outbound Port 25 MX Delivery & Submission Ports (587/465)
    # Works in direct mode AND via SOCKS5 proxy; skipped only for HTTP/HTTPS proxy
    if [[ -n "$RAW_PROXY" && $PROXY_IS_SOCKS -eq 0 ]]; then
        echo "http_proxy" >"$dir/mail_local"
    else
        local entry
        for entry in "${MAIL_PROVIDERS[@]}"; do
            local name dom fb_mx
            IFS=':' read -r name dom fb_mx <<<"$entry"
            (
                local mx=""
                if command -v dig >/dev/null 2>&1; then
                    mx=$(dig +short +time=2 +tries=1 MX "$dom" 2>/dev/null | sort -n | awk 'NR==1{print $2}')
                    mx="${mx%.}"
                    if [[ -n "$mx" ]] && ! [[ "$mx" =~ ^[a-zA-Z0-9]([a-zA-Z0-9.-]*[a-zA-Z0-9])?$ ]]; then
                        mx=""
                    fi
                fi
                [[ -z "$mx" ]] && mx="$fb_mx"
                local st="block"
                if [[ -n "$mx" ]]; then
                    st=$(smtp_handshake "$stack" "smtp" "$mx" "25" "$ehlo_host")
                fi
                echo "$st" >"$dir/smtp_$name"
            ) &
        done
    fi

    # 2. Mail rDNS / FCrDNS (Forward-Confirmed reverse DNS) validation
    (
        if [[ -z "$ptr" ]]; then
            echo "missing|" >"$dir/mail_fcrdns"
        else
            local clean_ptr="${ptr%.}" fwd_ips="" matched=0 is_dyn=0
            if [[ "${clean_ptr,,}" =~ (dynamic|dhcp|pool|broadband|adsl|cable|pppoe|in-addr\.arpa|ip6\.arpa) ]]; then
                is_dyn=1
            fi
            if command -v dig >/dev/null 2>&1 && [[ "$clean_ptr" =~ ^[a-zA-Z0-9]([a-zA-Z0-9.-]*[a-zA-Z0-9])?$ ]]; then
                if [[ "$stack" == "6" ]]; then
                    fwd_ips=$(dig +short +time=2 +tries=1 AAAA "$clean_ptr" 2>/dev/null || true)
                else
                    fwd_ips=$(dig +short +time=2 +tries=1 A "$clean_ptr" 2>/dev/null || true)
                fi
            elif command -v getent >/dev/null 2>&1 && [[ "$clean_ptr" =~ ^[a-zA-Z0-9]([a-zA-Z0-9.-]*[a-zA-Z0-9])?$ ]]; then
                fwd_ips=$(getent ahosts "$clean_ptr" 2>/dev/null | awk '{print $1}' || true)
            fi
            local fip
            for fip in $fwd_ips; do
                if [[ "${fip,,}" == "${ip,,}" ]]; then
                    matched=1
                    break
                fi
            done
            if [[ $matched -eq 1 && $is_dyn -eq 0 ]]; then
                echo "pass|$clean_ptr" >"$dir/mail_fcrdns"
            elif [[ $matched -eq 1 && $is_dyn -eq 1 ]]; then
                echo "dyn|$clean_ptr" >"$dir/mail_fcrdns"
            elif [[ $is_dyn -eq 1 ]]; then
                echo "mismatch_dyn|$clean_ptr" >"$dir/mail_fcrdns"
            else
                echo "mismatch|$clean_ptr" >"$dir/mail_fcrdns"
            fi
        fi
    ) &

    # 3. External Mail IP Reputation Websites & Authoritative DNSBL (IPv4)
    if [[ "$stack" == "4" ]]; then
        local rev_ip
        rev_ip=$(awk -F. '{printf "%s.%s.%s.%s", $4, $3, $2, $1}' <<<"$ip")

        # 3a. MXToolbox Cloud Blacklist API (~60 mail RBLs)
        (
            local mxt_tok mxt_html ok_cnt list_cnt list_names
            mxt_tok=$(curl_aux -4 -fsS --max-time 4 "https://mxtoolbox.com/api/v1/user" -A "$UA_CHROME" | jq -r '.TempAuthKey // empty' 2>/dev/null || true)
            if [[ -n "$mxt_tok" ]]; then
                mxt_html=$(curl_aux -4 -fsS --max-time 7 "https://mxtoolbox.com/api/v1/Lookup?command=blacklist&argument=${ip}&resultIndex=1&disableRhsbl=true&format=2" \
                    -H "TempAuthorization: $mxt_tok" -A "$UA_CHROME" | jq -r '.HTML_Value // empty' 2>/dev/null || true)
                if [[ -n "$mxt_html" ]]; then
                    ok_cnt=$(printf '%s' "$mxt_html" | grep -oE 'alt=.Status Ok.' | wc -l | tr -d ' ')
                    list_cnt=$(printf '%s' "$mxt_html" | grep -o '&nbsp;LISTED</td>' | wc -l | tr -d ' ')
                    list_names=$(printf '%s' "$mxt_html" | grep -oE '&nbsp;LISTED</td><td[^>]*><span class="bld_name">[^<]+' | sed -E 's/.*>//' | paste -sd ',' - || true)
                    local tot=$((ok_cnt + list_cnt))
                    if ((tot > 0)); then
                        echo "${list_cnt}|${tot}|${list_names}" >"$dir/web_mxtoolbox"
                    fi
                fi
            fi
        ) &

        # 3b. Blocklist.de Abuse/Mail Server Attack API
        (
            local blde att rep
            blde=$(curl_aux -4 -fsS --max-time 5 "https://api.blocklist.de/api.php?ip=${ip}")
            if [[ "$blde" == *"attacks:"* ]]; then
                att=$(printf '%s' "$blde" | grep -oE 'attacks:[[:space:]]*[0-9]+' | grep -oE '[0-9]+' | head -n 1)
                rep=$(printf '%s' "$blde" | grep -oE 'reports:[[:space:]]*[0-9]+' | grep -oE '[0-9]+' | head -n 1)
                echo "${att:-0}|${rep:-0}" >"$dir/web_blocklistde"
            fi
        ) &

        # 3c. StopForumSpam API
        (
            local sfs app freq
            sfs=$(curl_aux -4 -fsS --max-time 5 "https://api.stopforumspam.org/api?ip=${ip}&json")
            if [[ -n "$sfs" && "$sfs" == *'"success":1'* ]]; then
                app=$(jq -r '.ip.appears // 0' <<<"$sfs" 2>/dev/null || echo "0")
                freq=$(jq -r '.ip.frequency // 0' <<<"$sfs" 2>/dev/null || echo "0")
                echo "${app}|${freq}" >"$dir/web_sfs"
            fi
        ) &

        # 3d. Spamhaus Direct Authoritative NS Query (bypasses 8.8.8.8/1.1.1.1 open-resolver block) + 36 DNSBLs
        if command -v dig >/dev/null 2>&1; then
            (
                local sh_ans
                sh_ans=$(dig +short +time=2 +tries=1 @a.gns.spamhaus.org "${rev_ip}.zen.spamhaus.org" A 2>/dev/null | grep -E '^127\.0\.0\.' | tr '\n' ',' | sed 's/,$//' || true)
                if [[ -z "$sh_ans" ]]; then
                    echo "clean|" >"$dir/web_spamhaus"
                    echo "clean|zen.spamhaus.org" >"$dir/bl_zen.spamhaus.org"
                else
                    local -a tags=()
                    local is_sbl_xbl=0
                    [[ "$sh_ans" == *"127.0.0.2"* ]] && { tags+=("SBL"); is_sbl_xbl=1; }
                    [[ "$sh_ans" == *"127.0.0.3"* ]] && { tags+=("CSS"); is_sbl_xbl=1; }
                    [[ "$sh_ans" =~ 127\.0\.0\.[4-7] ]] && { tags+=("XBL"); is_sbl_xbl=1; }
                    [[ "$sh_ans" =~ 127\.0\.0\.1[01] ]] && tags+=("PBL")
                    local tag_str
                    tag_str=$(IFS='+'; echo "${tags[*]}")
                    if [[ $is_sbl_xbl -eq 1 ]]; then
                        echo "listed|${tag_str:-ZEN}" >"$dir/web_spamhaus"
                        echo "listed|zen.spamhaus.org" >"$dir/bl_zen.spamhaus.org"
                    else
                        echo "pbl|${tag_str:-PBL}" >"$dir/web_spamhaus"
                        echo "marked|zen.spamhaus.org" >"$dir/bl_zen.spamhaus.org"
                    fi
                fi
            ) &

            for bl in "${DNSBL_SERVERS[@]}"; do
                bl="${bl// /}"
                [[ -z "$bl" || "$bl" == "zen.spamhaus.org" ]] && continue
                (
                    local ans
                    ans=$(dig +short +time=2 +tries=1 "${rev_ip}.${bl}" A 2>/dev/null | head -n 1)
                    if [[ "$ans" =~ ^127\.255\.255\. ]]; then
                        : # Open resolver query refused — omit from active count
                    elif [[ -z "$ans" ]]; then
                        echo "clean|$bl" >"$dir/bl_${bl}"
                    elif [[ "$ans" == "127.0.0.2" ]]; then
                        echo "listed|$bl" >"$dir/bl_${bl}"
                    elif [[ "$ans" =~ ^127\. ]]; then
                        echo "marked|$bl" >"$dir/bl_${bl}"
                    else
                        echo "clean|$bl" >"$dir/bl_${bl}"
                    fi
                ) &
            done
        fi
    fi
    wait

    # Summarize overall Port 25 outbound status from MX handshake results
    if [[ ! -f "$dir/mail_local" ]]; then
        local n_ok=0 n_rej=0 n_px=0 entry name st
        for entry in "${MAIL_PROVIDERS[@]}"; do
            name="${entry%%:*}"
            st=""
            [[ -f "$dir/smtp_$name" ]] && st=$(cat "$dir/smtp_$name")
            case "$st" in
                ok)         ((n_ok++)) ;;
                reject)     ((n_rej++)) ;;
                proxy_deny) ((n_px++)) ;;
            esac
        done
        if ((n_ok > 0)); then
            echo "ok" >"$dir/mail_local"
        elif ((n_rej > 0)); then
            echo "reject" >"$dir/mail_local"
        elif ((n_px > 0)) && [[ -n "$RAW_PROXY" ]]; then
            echo "proxy_deny" >"$dir/mail_local"
        else
            echo "block" >"$dir/mail_local"
        fi
    fi
}

# ==============================================================================
# Score Bar Renderer (xykt/IPQuality Visual Style)
# ==============================================================================
render_score_bar() {
    local label="$1" disp_txt="$2" val="$3" p3="$4" p4="$5" p5="$6" lbl_w="$7" risk_txt="$8"
    local lbl_pad=$((16 - lbl_w))
    ((lbl_pad < 1)) && lbl_pad=1

    local bar_len
    if ((val >= p4)); then
        local denom=$((p5 - p4))
        ((denom <= 0)) && denom=1
        bar_len=$((33 + 14 * (val - p4) / denom))
    elif ((val >= p3)); then
        local denom=$((p4 - p3))
        ((denom <= 0)) && denom=1
        bar_len=$((17 + 15 * (val - p3) / denom))
    elif ((val >= 0)); then
        ((p3 <= 0)) && p3=1
        bar_len=$((3 + 13 * val / p3))
    else
        bar_len=3
    fi
    local txt_len=${#disp_txt}
    ((bar_len < txt_len + 2)) && bar_len=$((txt_len + 2))
    ((bar_len > 47)) && bar_len=47

    local pad_len=$((bar_len - txt_len - 1))
    ((pad_len < 0)) && pad_len=0
    local bar_str
    bar_str="$(printf '%*s' "$pad_len" '')${disp_txt}|"

    local t_green="${bar_str:0:16}"
    local t_yellow="" t_red=""
    ((bar_len > 16)) && t_yellow="${bar_str:16:16}"
    ((bar_len > 32)) && t_red="${bar_str:32:bar_len-32}"

    printf "${Font_Cyan}%s${L[s3_colon]}${Font_Suffix}%*s${Font_White}${Font_B}${Back_Green}%s${Back_Yellow}%s${Back_Red}%s${Font_Suffix} %b\n" \
        "$label" "$lbl_pad" "" "$t_green" "$t_yellow" "$t_red" "$risk_txt"
}

# Helper to read key=value from probe file
kv_get() {
    local file="$1" key="$2"
    [[ -f "$file" ]] || return 0
    sed -n "s/^${key}=//p" "$file" | head -n 1
}

# ==============================================================================
# Stage 5: Zero-Dependency ANSI-to-SVG Renderer & Lossless PNG Upload
# ==============================================================================
render_report_svg() {
    local win_title="$1" out_svg="$2"
    LC_ALL=C awk -v TITLE="$win_title" '
    BEGIN {
        for (i = 1; i < 256; i++) {
            ord[sprintf("%c", i)] = i
        }
        CELL_W = 8.4
        ROW_H = 22
        PAD_X = 24
        PAD_TOP = 50
        PAD_BOT = 20
        OUTER_M = 12
        MAX_COLS = 72
        HLINE_CH = sprintf("%c%c%c", 226, 148, 128)
        FF = "ui-monospace, JetBrains Mono, Fira Code, Cascadia Mono, SF Mono, Menlo, Consolas, Liberation Mono, PingFang SC, Hiragino Sans GB, Microsoft YaHei, Noto Sans CJK SC, monospace"
        n_lines = 0
        clip_id = 0
    }
    function xml_esc(s,   r) {
        r = s
        gsub(/&/, "\\&amp;", r)
        gsub(/</, "\\&lt;", r)
        gsub(/>/, "\\&gt;", r)
        gsub(/"/, "\\&quot;", r)
        return r
    }
    function char_step(s, idx, slen,   b1, b2, b3) {
        b1 = ord[substr(s, idx, 1)] + 0
        if (b1 < 32 || b1 == 127) { STEP_LEN = 1; STEP_W = (b1 == 9 ? 1 : 0); return }
        if (b1 < 128) { STEP_LEN = 1; STEP_W = 1; return }
        if (b1 >= 192 && b1 < 224) {
            STEP_LEN = (idx + 1 <= slen ? 2 : 1)
            b2 = (STEP_LEN == 2 ? ord[substr(s, idx + 1, 1)] + 0 : 0)
            STEP_W = (b1 == 204 || (b1 == 205 && b2 < 176)) ? 0 : 1
            return
        }
        if (b1 >= 224 && b1 < 240) {
            if (idx + 2 > slen) { STEP_LEN = 1; STEP_W = 1; return }
            STEP_LEN = 3
            b2 = ord[substr(s, idx + 1, 1)] + 0
            b3 = ord[substr(s, idx + 2, 1)] + 0
            if ((b1 == 226 && b2 == 128 && b3 >= 139 && b3 <= 143) ||
                (b1 == 239 && b2 == 184 && b3 <= 143) ||
                (b1 == 239 && b2 == 187 && b3 == 191)) { STEP_W = 0; return }
            if ((b1 == 225 && (b2 == 132 || (b2 == 133 && b3 <= 159))) ||
                (b1 == 226 && b2 >= 186) ||
                (b1 >= 227 && b1 <= 233) ||
                (b1 == 234 && (b2 <= 147 || b2 >= 176)) ||
                (b1 >= 235 && b1 <= 236) ||
                (b1 == 237 && b2 <= 158) ||
                (b1 == 239 && ((b2 >= 164 && b2 <= 171) ||
                               (b2 == 184 && b3 >= 144) ||
                               (b2 == 185 && b3 <= 175) ||
                               (b2 == 188 && b3 >= 129) ||
                               (b2 == 189 && b3 <= 160) ||
                               (b2 == 191 && b3 >= 160 && b3 <= 166)))) {
                STEP_W = 2; return
            }
            STEP_W = 1; return
        }
        if (b1 >= 240) {
            STEP_LEN = (idx + 3 <= slen ? 4 : 1)
            STEP_W = 2; return
        }
        STEP_LEN = 1; STEP_W = 1
    }
    function line_cols(s,   slen, idx, col, b1, j, ch) {
        slen = length(s)
        idx = 1; col = 0
        while (idx <= slen) {
            b1 = ord[substr(s, idx, 1)] + 0
            if (b1 == 27 && substr(s, idx + 1, 1) == "[") {
                j = idx + 2
                while (j <= slen) {
                    ch = substr(s, j, 1)
                    if ((ch >= "0" && ch <= "9") || ch == ";") j++
                    else break
                }
                idx = j + 1
                continue
            }
            char_step(s, idx, slen)
            col += STEP_W
            idx += STEP_LEN
        }
        return col
    }
    {
        line = $0
        gsub(/\r$/, "", line)
        lines[++n_lines] = line
    }
    END {
        while (n_lines > 0 && lines[n_lines] ~ /^[[:space:]]*$/) {
            n_lines--
        }
        eff_cols = MAX_COLS
        for (ln = 1; ln <= n_lines; ln++) {
            lc = line_cols(lines[ln])
            if (lc > eff_cols) eff_cols = lc
        }
        card_w = int(PAD_X * 2 + eff_cols * CELL_W + 0.5)
        card_h = PAD_TOP + n_lines * ROW_H + PAD_BOT
        svg_w = card_w + OUTER_M * 2
        svg_h = card_h + OUTER_M * 2

        printf "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%d\" height=\"%d\" viewBox=\"0 0 %d %d\">\n", svg_w, svg_h, svg_w, svg_h
        printf "<rect width=\"%d\" height=\"%d\" fill=\"#0b0f19\"/>\n", svg_w, svg_h
        printf "<rect x=\"%d\" y=\"%d\" width=\"%d\" height=\"%d\" rx=\"10\" ry=\"10\" fill=\"#111827\" stroke=\"#1f2937\" stroke-width=\"1\"/>\n", OUTER_M, OUTER_M, card_w, card_h
        printf "<path d=\"M %d %d Q %d %d %d %d L %d %d Q %d %d %d %d L %d %d L %d %d Z\" fill=\"#182235\"/>\n", \
            OUTER_M, OUTER_M + 10, OUTER_M, OUTER_M, OUTER_M + 10, OUTER_M, \
            OUTER_M + card_w - 10, OUTER_M, OUTER_M + card_w, OUTER_M, OUTER_M + card_w, OUTER_M + 10, \
            OUTER_M + card_w, OUTER_M + 34, OUTER_M, OUTER_M + 34
        printf "<line x1=\"%d\" y1=\"%d\" x2=\"%d\" y2=\"%d\" stroke=\"#1f2937\" stroke-width=\"1\"/>\n", OUTER_M, OUTER_M + 34, OUTER_M + card_w, OUTER_M + 34
        printf "<circle cx=\"%d\" cy=\"%d\" r=\"5.5\" fill=\"#ff5f56\"/>\n", OUTER_M + 20, OUTER_M + 17
        printf "<circle cx=\"%d\" cy=\"%d\" r=\"5.5\" fill=\"#ffbd2e\"/>\n", OUTER_M + 38, OUTER_M + 17
        printf "<circle cx=\"%d\" cy=\"%d\" r=\"5.5\" fill=\"#27c93f\"/>\n", OUTER_M + 56, OUTER_M + 17
        if (TITLE != "") {
            printf "<text x=\"%.1f\" y=\"%d\" font-family=\"%s\" font-size=\"12\" fill=\"#94a3b8\" text-anchor=\"middle\">%s</text>\n", \
                OUTER_M + card_w / 2.0, OUTER_M + 21, FF, xml_esc(TITLE)
        }

        base_x = OUTER_M + PAD_X
        hdr_end = 0
        if (n_lines >= 4 && lines[1] ~ /^#+$/) {
            for (hln = 2; hln <= 6 && hln <= n_lines; hln++) {
                if (lines[hln] ~ /^#+$/) { hdr_end = hln; break }
            }
        }
        if (hdr_end > 2) {
            hy = OUTER_M + PAD_TOP + 12.0
            hh = (hdr_end - 1) * ROW_H - 1.5
            printf "<rect x=\"%.1f\" y=\"%.1f\" width=\"%.1f\" height=\"%.1f\" rx=\"7\" ry=\"7\" fill=\"#162033\" stroke=\"#26354d\" stroke-width=\"1\"/>\n", \
                base_x - 8.0, hy, eff_cols * CELL_W + 16.0, hh
        }

        for (ln = 1; ln <= n_lines; ln++) {
            if (hdr_end > 2 && (ln == 1 || ln == hdr_end)) continue
            s = lines[ln]
            row_y = OUTER_M + PAD_TOP + (ln - 1) * ROW_H
            if (s ~ /^=+$/) {
                printf "<line x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\" stroke=\"#26354d\" stroke-width=\"1.2\"/>\n", \
                    base_x, row_y + 10.5, base_x + eff_cols * CELL_W, row_y + 10.5
                continue
            }
            slen = length(s)
            n_ch = 0
            col = 0
            fg = ""; bg = ""; bold = 0; dim = 0; italic = 0

            idx = 1
            while (idx <= slen) {
                b1 = ord[substr(s, idx, 1)]
                if (b1 == 27 && substr(s, idx + 1, 1) == "[") {
                    j = idx + 2
                    seq = ""
                    while (j <= slen) {
                        ch = substr(s, j, 1)
                        if ((ch >= "0" && ch <= "9") || ch == ";") {
                            seq = seq ch
                            j++
                        } else {
                            break
                        }
                    }
                    end_c = (j <= slen ? substr(s, j, 1) : "")
                    if (end_c == "m") {
                        if (seq == "" || seq == "0") {
                            fg = ""; bg = ""; bold = 0; dim = 0; italic = 0
                        } else {
                            np = split(seq, parts, ";")
                            for (p = 1; p <= np; p++) {
                                code = parts[p] + 0
                                if (code == 0) { fg = ""; bg = ""; bold = 0; dim = 0; italic = 0 }
                                else if (code == 1) bold = 1
                                else if (code == 2) dim = 1
                                else if (code == 3) italic = 1
                                else if (code == 31) fg = "#f87171"
                                else if (code == 32) fg = "#34d399"
                                else if (code == 33) fg = "#fbbf24"
                                else if (code == 36) fg = "#38bdf8"
                                else if (code == 37) fg = "#f8fafc"
                                else if (code == 41) bg = "#dc2626"
                                else if (code == 42) bg = "#059669"
                                else if (code == 43) bg = "#d97706"
                            }
                        }
                    }
                    idx = j + 1
                    continue
                }

                char_step(s, idx, slen)
                blen = STEP_LEN
                cw = STEP_W

                n_ch++
                c_ch[n_ch] = substr(s, idx, blen)
                c_col[n_ch] = col
                c_w[n_ch] = cw
                c_fg[n_ch] = fg
                c_bg[n_ch] = bg
                c_b[n_ch] = bold
                c_d[n_ch] = dim
                c_i[n_ch] = italic
                col += cw
                idx += blen
            }

            row_y = OUTER_M + PAD_TOP + (ln - 1) * ROW_H
            text_y = row_y + 15.5

            if (hdr_end > 2 && ln > 1 && ln < hdr_end) {
                h1 = 1
                while (h1 <= n_ch && c_ch[h1] == " ") h1++
                h2 = n_ch
                while (h2 >= h1 && c_ch[h2] == " ") h2--
                if (h1 <= h2) {
                    printf "<text x=\"%.1f\" y=\"%.1f\" font-family=\"%s\" font-size=\"14\" text-anchor=\"middle\" xml:space=\"preserve\">", \
                        OUTER_M + card_w / 2.0, text_y, FF
                    hk = h1
                    while (hk <= h2) {
                        hfg = (c_fg[hk] != "" ? c_fg[hk] : "#e2e8f0")
                        hb = c_b[hk]
                        htok = ""
                        while (hk <= h2 && (c_fg[hk] != "" ? c_fg[hk] : "#e2e8f0") == hfg && c_b[hk] == hb) {
                            htok = htok c_ch[hk]
                            hk++
                        }
                        hw_attr = (hb ? " font-weight=\"700\"" : "")
                        printf "<tspan fill=\"%s\"%s>%s</tspan>", hfg, hw_attr, xml_esc(htok)
                    }
                    printf "</text>\n"
                }
                continue
            }

            # Pass 1: Background runs (Section 3 score bars vs rounded pill badges)
            k = 1
            while (k <= n_ch) {
                if (c_bg[k] == "") { k++; continue }
                sa = k
                n_segs = 0
                while (k <= n_ch && c_bg[k] != "") {
                    cur_bg = c_bg[k]
                    n_segs++
                    seg_a[n_segs] = k
                    seg_bg[n_segs] = cur_bg
                    while (k <= n_ch && c_bg[k] == cur_bg) k++
                    seg_b[n_segs] = k - 1
                }
                sb = k - 1
                is_bar = (n_segs > 1 || c_ch[sb] == "|")

                if (is_bar) {
                    bar_x = base_x + c_col[sa] * CELL_W
                    bar_w = (c_col[sb] + c_w[sb] - c_col[sa]) * CELL_W
                    if (n_segs == 1) {
                        printf "<rect x=\"%.1f\" y=\"%.1f\" width=\"%.1f\" height=\"16\" rx=\"3\" ry=\"3\" fill=\"%s\"/>\n", \
                            bar_x, row_y + 3.0, bar_w, seg_bg[1]
                    } else {
                        clip_id++
                        printf "<clipPath id=\"bclip%d\"><rect x=\"%.1f\" y=\"%.1f\" width=\"%.1f\" height=\"16\" rx=\"3\" ry=\"3\"/></clipPath>\n", \
                            clip_id, bar_x, row_y + 3.0, bar_w
                        printf "<g clip-path=\"url(#bclip%d)\">\n", clip_id
                        for (sg = 1; sg <= n_segs; sg++) {
                            rx_x = base_x + c_col[seg_a[sg]] * CELL_W
                            rx_w = (c_col[seg_b[sg]] + c_w[seg_b[sg]] - c_col[seg_a[sg]]) * CELL_W
                            printf "<rect x=\"%.1f\" y=\"%.1f\" width=\"%.1f\" height=\"16\" fill=\"%s\"/>\n", \
                                rx_x, row_y + 3.0, rx_w, seg_bg[sg]
                        }
                        printf "</g>\n"
                    }
                    t = sa
                    while (t <= sb) {
                        if (c_ch[t] == " ") { t++; continue }
                        ts = t
                        tok = ""
                        while (t <= sb && c_ch[t] != " ") {
                            tok = tok c_ch[t]
                            t++
                        }
                        te = t - 1
                        tfg = (c_fg[ts] != "" ? c_fg[ts] : "#f8fafc")
                        w_attr = (c_b[ts] ? " font-weight=\"700\"" : "")
                        i_attr = (c_i[ts] ? " font-style=\"italic\"" : "")
                        if (c_ch[te] == "|") {
                            tx = base_x + (c_col[te] + c_w[te]) * CELL_W - 1.0
                            anc = " text-anchor=\"end\""
                        } else if (ts == sa) {
                            tx = base_x + c_col[ts] * CELL_W + 2.0
                            anc = ""
                        } else if (te == sb) {
                            tx = base_x + (c_col[te] + c_w[te]) * CELL_W - 2.0
                            anc = " text-anchor=\"end\""
                        } else {
                            tx = base_x + (c_col[ts] + c_col[te] + c_w[te]) / 2.0 * CELL_W
                            anc = " text-anchor=\"middle\""
                        }
                        printf "<text x=\"%.1f\" y=\"%.1f\" font-family=\"%s\" font-size=\"14\"%s%s fill=\"%s\"%s>%s</text>\n", \
                            tx, text_y, FF, w_attr, i_attr, tfg, anc, xml_esc(tok)
                    }
                } else {
                    rx_x = base_x + c_col[sa] * CELL_W
                    rx_w = (c_col[sb] + c_w[sb] - c_col[sa]) * CELL_W
                    printf "<rect x=\"%.1f\" y=\"%.1f\" width=\"%.1f\" height=\"17\" rx=\"3.5\" ry=\"3.5\" fill=\"%s\"/>\n", \
                        rx_x, row_y + 2.5, rx_w, seg_bg[1]
                    t1 = sa
                    while (t1 <= sb && c_ch[t1] == " ") t1++
                    t2 = sb
                    while (t2 >= t1 && c_ch[t2] == " ") t2--
                    if (t1 <= t2) {
                        tok = ""
                        for (t = t1; t <= t2; t++) tok = tok c_ch[t]
                        tfg = (c_fg[t1] != "" ? c_fg[t1] : "#f8fafc")
                        i_attr = (c_i[t1] ? " font-style=\"italic\"" : "")
                        printf "<text x=\"%.1f\" y=\"%.1f\" font-family=\"%s\" font-size=\"14\" font-weight=\"700\"%s fill=\"%s\" text-anchor=\"middle\">%s</text>\n", \
                            rx_x + rx_w / 2.0, text_y, FF, i_attr, tfg, xml_esc(tok)
                    }
                }
            }

            # Pass 2a: Italic table column headers (bg == "" && c_i == 1)
            first_ic = 0
            for (q = 1; q <= n_ch; q++) {
                if (c_bg[q] == "" && c_i[q] == 1) { first_ic = q; break }
            }
            if (first_ic > 0) {
                ic_col = c_col[first_ic]
                ic_fg = (c_fg[first_ic] != "" ? c_fg[first_ic] : "#38bdf8")
                if (ic_col == 9 || ic_col == 11) {
                    stride = (ic_col == 9 ? 9 : 10)
                    cw_box = (ic_col == 9 ? 8 : 10)
                    max_m = (ic_col == 9 ? 6 : 5)
                    for (m = 0; m <= max_m; m++) {
                        cs = ic_col + stride * m
                        ce = cs + cw_box
                        q1 = 0; q2 = 0
                        for (q = first_ic; q <= n_ch; q++) {
                            if (c_bg[q] == "" && c_i[q] == 1 && c_col[q] >= cs && c_col[q] < ce && c_ch[q] != " ") {
                                if (q1 == 0) q1 = q
                                q2 = q
                            }
                        }
                        if (q1 > 0) {
                            tok = ""
                            for (q = q1; q <= q2; q++) tok = tok c_ch[q]
                            printf "<text x=\"%.1f\" y=\"%.1f\" font-family=\"%s\" font-size=\"14\" font-style=\"italic\" fill=\"%s\" text-anchor=\"middle\">%s</text>\n", \
                                base_x + (cs + cw_box / 2.0) * CELL_W, text_y, FF, ic_fg, xml_esc(tok)
                        }
                    }
                } else {
                    q = first_ic
                    while (q <= n_ch) {
                        if (c_bg[q] != "" || c_i[q] == 0 || c_ch[q] == " ") { q++; continue }
                        qs = q; tok = ""
                        while (q <= n_ch && c_bg[q] == "" && c_i[q] == 1 && c_ch[q] != " ") {
                            tok = tok c_ch[q]; q++
                        }
                        qe = q - 1
                        printf "<text x=\"%.1f\" y=\"%.1f\" font-family=\"%s\" font-size=\"14\" font-style=\"italic\" fill=\"%s\" text-anchor=\"middle\">%s</text>\n", \
                            base_x + (c_col[qs] + c_col[qe] + c_w[qe]) / 2.0 * CELL_W, text_y, FF, ic_fg, xml_esc(tok)
                    }
                }
            }

            # Pass 2b: Non-italic foreground tokens (bg == "" && c_i == 0)
            k = 1
            while (k <= n_ch) {
                if (c_bg[k] != "" || c_i[k] != 0 || c_ch[k] == " ") { k++; continue }
                ts = k
                orig_fg = c_fg[k]
                tb = c_b[k]; td = c_d[k]
                tok = ""
                te = k
                while (k <= n_ch && c_bg[k] == "" && c_i[k] == 0 && c_fg[k] == orig_fg && c_b[k] == tb && c_d[k] == td) {
                    if (c_ch[k] == " ") {
                        if (k + 1 <= n_ch && c_ch[k + 1] != " " && c_bg[k + 1] == "" && c_i[k + 1] == 0 && c_fg[k + 1] == orig_fg && c_b[k + 1] == tb && c_d[k + 1] == td) {
                            tok = tok " "
                            k++
                            continue
                        } else {
                            break
                        }
                    }
                    tok = tok c_ch[k]
                    te = k
                    k++
                }
                sc = c_col[ts]
                ec = c_col[te] + c_w[te]
                tmp_hl = tok
                gsub(HLINE_CH, "", tmp_hl)
                if (length(tok) >= 6 && tmp_hl == "") {
                    lx1 = base_x + sc * CELL_W + (sc > 9 ? -10.0 : 2.0)
                    printf "<line x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\" stroke=\"%s\" stroke-width=\"1.2\"/>\n", \
                        lx1, row_y + 10.5, base_x + ec * CELL_W, row_y + 10.5, (sc == 9 ? "#1f2937" : "#28374e")
                    continue
                }
                if (tok ~ /^#+$/ || tok ~ /^=+$/) {
                    tfg = "#475569"
                } else if (td) {
                    tfg = "#64748b"
                } else if (orig_fg != "") {
                    tfg = orig_fg
                } else {
                    tfg = "#e2e8f0"
                }
                w_attr = (tb ? " font-weight=\"700\"" : "")
                is_cell_tok = (tok == "是" || tok == "否" || tok == "无" || tok == "Yes" || tok == "No" || tok == "N/A" || tok == "-" ||
                               (tok ~ /^\[[A-Z0-9]{2,3}\]$/ && ts >= 3 && c_ch[ts - 1] == " " && c_ch[ts - 2] == " "))
                if (is_cell_tok) {
                    tx = base_x + (sc + ec) / 2.0 * CELL_W
                    anc = " text-anchor=\"middle\""
                } else {
                    tx = base_x + sc * CELL_W
                    anc = ""
                }
                printf "<text x=\"%.1f\" y=\"%.1f\" font-family=\"%s\" font-size=\"14\"%s fill=\"%s\"%s>%s</text>\n", \
                    tx, text_y, FF, w_attr, tfg, anc, xml_esc(tok)
            }
        }
        printf "</svg>\n"
    }' >"$out_svg"
}

upload_report_image() {
    local svg_path="$1"
    [[ -s "$svg_path" ]] || { rm -f "$svg_path"; return 0; }

    local png_path="${svg_path%.svg}.png"
    local pv_api="https://api.pixelvault.dev/v1/images"
    local fi_api="https://freeimage.host/api/1/upload?key=6d207e02198a847aa98d0a2a901485a5"
    local bee_api="https://beeimg.com/api/upload/file/json/"
    local pomf_api="https://pomf2.lain.la/upload.php"
    local -a net_args=()
    if [[ -n "$RAW_PROXY" ]]; then
        [[ -n "$USE_NIC" ]] && net_args+=(--interface "$USE_NIC")
        net_args+=(-x "$PROXY_REMOTE")
    elif [[ -n "$USE_NIC" ]]; then
        net_args=(--noproxy '*' --interface "$USE_NIC")
    fi

    _img_curl() {
        local out=""
        if ((${#net_args[@]} > 0)); then
            out=$(curl -q -A "$UA_CHROME" "${net_args[@]}" "$@" 2>/dev/null || true)
        else
            out=$(curl -q -A "$UA_CHROME" "$@" 2>/dev/null || true)
        fi
        printf '%s' "$out"
    }

    # 1. Transient SVG upload for zero-dependency CJK-safe PNG rasterization
    local pv_resp pv_id="" pv_url="" pv_del=""
    pv_resp=$(_img_curl -fsS --max-time 18 -F "file=@${svg_path};type=image/svg+xml" "$pv_api")
    if [[ -n "$pv_resp" ]]; then
        pv_id=$(jq -r '.data.id // empty' <<<"$pv_resp" 2>/dev/null || true)
        pv_url=$(jq -r '.data.url // empty' <<<"$pv_resp" 2>/dev/null || true)
        pv_del=$(jq -r '.data.delete_token // empty' <<<"$pv_resp" 2>/dev/null || true)
    fi

    # 2. Rasterize SVG -> lossless PNG via wsrv.nl (cloud libvips/librsvg with CJK fonts)
    local png_ok=0
    if [[ "$pv_url" =~ ^https://[^[:space:]]+$ ]]; then
        local enc_url wsrv_url png_hdr=""
        enc_url=$(jq -rn --arg u "$pv_url" '$u|@uri' 2>/dev/null || true)
        wsrv_url="https://wsrv.nl/?url=${enc_url}&output=png"
        if ((${#net_args[@]} > 0)); then
            curl -q -A "$UA_CHROME" "${net_args[@]}" -fsS --max-time 20 -- "$wsrv_url" -o "$png_path" 2>/dev/null || true
        else
            curl -q -A "$UA_CHROME" -fsS --max-time 20 -- "$wsrv_url" -o "$png_path" 2>/dev/null || true
        fi
        if [[ -s "$png_path" ]]; then
            png_hdr=$(od -An -N4 -tx1 "$png_path" 2>/dev/null | tr -d ' \n' || true)
            [[ "$png_hdr" == "89504e47" ]] && png_ok=1
        fi
    fi

    # 3. Upload lossless PNG to permanent hosts with failover (Freeimage.host -> BeeIMG -> pomf2.lain.la)
    local img_url=""
    if [[ $png_ok -eq 1 ]]; then
        local resp cand=""
        resp=$(_img_curl -fsS --max-time 20 -F "source=@${png_path};type=image/png" "$fi_api")
        if [[ -n "$resp" ]]; then
            cand=$(jq -r 'if .status_code == 200 then (.image.url // empty) else empty end' <<<"$resp" 2>/dev/null || true)
            [[ "$cand" =~ ^https://[^[:space:]]+$ ]] && img_url="$cand"
        fi

        if [[ -z "$img_url" ]]; then
            resp=$(_img_curl -fsS --max-time 20 -F "file=@${png_path};type=image/png" "$bee_api")
            if [[ -n "$resp" ]]; then
                cand=$(jq -r '.files.url // empty' <<<"$resp" 2>/dev/null || true)
                [[ "$cand" == //* ]] && cand="https:${cand}"
                [[ "$cand" =~ ^https://[^[:space:]]+$ ]] && img_url="$cand"
            fi
        fi

        if [[ -z "$img_url" ]]; then
            resp=$(_img_curl -fsS --max-time 20 -F "files[]=@${png_path};type=image/png" "$pomf_api")
            if [[ -n "$resp" ]]; then
                cand=$(jq -r 'if .success == true then (.files[0].url // empty) else empty end' <<<"$resp" 2>/dev/null || true)
                [[ "$cand" =~ ^https://[^[:space:]]+$ ]] && img_url="$cand"
            fi
        fi
    fi

    # 4. Delete transient SVG once PNG is hosted; otherwise fall back to transient SVG link
    if [[ "$img_url" =~ ^https://[^[:space:]]+$ ]]; then
        if [[ -n "$pv_id" && -n "$pv_del" ]]; then
            if ((${#net_args[@]} > 0)); then
                curl -q -A "$UA_CHROME" "${net_args[@]}" -fsS --max-time 8 -X DELETE -H "Authorization: Bearer ${pv_del}" \
                    -- "${pv_api}/${pv_id}" >/dev/null 2>&1 || true
            else
                curl -q -A "$UA_CHROME" -fsS --max-time 8 -X DELETE -H "Authorization: Bearer ${pv_del}" \
                    -- "${pv_api}/${pv_id}" >/dev/null 2>&1 || true
            fi
        fi
    elif [[ "$pv_url" =~ ^https://[^[:space:]]+$ ]]; then
        img_url="$pv_url"
    fi

    rm -f "$svg_path" "$png_path"
    if [[ "$img_url" =~ ^https://[^[:space:]]+$ ]]; then
        printf '%s' "$img_url"
    fi
}

# ==============================================================================
# Full Single-Stack IP Inspection & Report Generation
# ==============================================================================
inspect_ip() {
    local ip="$1" stack="$2"
    local dir="$WORK_ROOT/run_v${stack}"
    mkdir -p "$dir"

    local ip_masked ip_disp
    ip_masked=$(mask_ip "$ip")
    if [[ $FULL_IP -eq 1 ]]; then
        ip_disp="$ip"
    else
        ip_disp="$ip_masked"
    fi

    # ---------------- Stage 1: Databases ----------------
    start_spinner "$ip_disp" "${L[prog_db]}" 15
    probe_db_ippure "$stack" "$ip" "$dir/ippure" &
    probe_db_ipforai "$stack" "$ip" "$dir/ipforai" &
    probe_db_iplark_ptr "$ip" "$dir/iplark" &
    probe_db_ipregistry "$stack" "$ip" "$dir/ipregistry" &
    probe_db_scamalytics "$stack" "$ip" "$dir/scamalytics" &
    probe_db_ipinfo "$stack" "$ip" "$dir/ipinfo" &
    probe_db_ipwhois "$stack" "$ip" "$dir/ipwhois" &
    probe_db_ipquery "$ip" "$dir/ipquery" &
    probe_db_ipapi_com "$ip" "$dir/ipapicom" &
    probe_authoritative_rir "$ip" "$dir/pfxhist" &
    wait

    # ---------------- Stage 2: Global Media & AI ----------------
    start_spinner "$ip_disp" "${L[prog_media]}" 45
    probe_media_tiktok "$stack" "$dir/m_tiktok" &
    probe_media_disney "$stack" "$dir/m_disney" &
    probe_media_netflix "$stack" "$dir/m_netflix" &
    probe_media_youtube "$stack" "$dir/m_youtube" &
    probe_media_amazon "$stack" "$dir/m_amazon" &
    probe_media_spotify "$stack" "$dir/m_spotify" &
    probe_media_reddit "$stack" "$dir/m_reddit" &

    probe_ai_chatgpt "$stack" "$dir/a_chatgpt" &
    probe_ai_claude "$stack" "$dir/a_claude" &
    probe_ai_gemini "$stack" "$dir/a_gemini" &
    probe_ai_grok "$stack" "$dir/a_grok" &
    probe_ai_meta "$stack" "$dir/a_meta" &
    wait

    # Determine primary Country Code for Smart Regional Unlock
    local cc_primary=""
    cc_primary=$(kv_get "$dir/ipforai" "cc")
    [[ -z "$cc_primary" ]] && cc_primary=$(kv_get "$dir/ippure" "cc")
    [[ -z "$cc_primary" ]] && cc_primary=$(kv_get "$dir/ipregistry" "cc")
    [[ -z "$cc_primary" ]] && cc_primary=$(kv_get "$dir/ipinfo" "cc")
    [[ -z "$cc_primary" ]] && cc_primary=$(kv_get "$dir/ipquery" "cc")

    local suite
    suite=$(resolve_region_suite "$cc_primary")

    # ---------------- Stage 3: Smart Regional Unlock ----------------
    if [[ "$suite" != "NONE" ]]; then
        start_spinner "$ip_disp" "${L[prog_reg]} ($cc_primary)" 72
        run_regional_suite "$stack" "$suite" "$dir"
    else
        REG_KEYS=()
        REG_LABELS=()
        REG_SUITE_TITLE=""
    fi

    # Pre-resolve PTR before Stage 4 so SMTP EHLO and FCrDNS check can use it
    local ptr
    ptr=$(kv_get "$dir/ipforai" "ptr")
    [[ -z "$ptr" ]] && ptr=$(kv_get "$dir/iplark" "ptr")
    [[ -z "$ptr" ]] && ptr=$(kv_get "$dir/ipregistry" "ptr")
    [[ -z "$ptr" ]] && ptr=$(kv_get "$dir/ipapicom" "ptr")

    # ---------------- Stage 4: Mail & DNSBL ----------------
    if [[ $SKIP_MAIL -eq 0 ]]; then
        start_spinner "$ip_disp" "${L[prog_mail]}" 90
        probe_mail_and_dnsbl "$stack" "$ip" "$ptr" "$dir"
    fi
    stop_spinner

    # ---------------- Aggregate Basic Info ----------------
    local asn org lat lon post tz cc reg_cc city_str country_name reg_name dms map_url
    local geo_c1 geo_c2 geo_r1 geo_r2 geo_co
    geo_c1=$(kv_get "$dir/ipforai" "city_en")
    geo_c2=$(kv_get "$dir/ippure" "city")
    geo_r1=$(kv_get "$dir/ipforai" "region_en")
    geo_r2=$(kv_get "$dir/ippure" "region")
    geo_co=$(kv_get "$dir/ipforai" "country_en")

    local ip_oct3=""
    if [[ "$ip" =~ ^[0-9]+\.[0-9]+\.([0-9]+)\. ]]; then
        ip_oct3="${BASH_REMATCH[1]}"
    fi

    is_bad_org_name() {
        local raw_v="$1"
        local v="${raw_v,,}"
        v=$(printf '%s' "$v" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
        [[ -z "$v" || "$v" == "null" || "$v" == "unknown" || "$v" == "-" ]] && return 0
        [[ -n "$geo_c1" && "$v" == "${geo_c1,,}" ]] && return 0
        [[ -n "$geo_c2" && "$v" == "${geo_c2,,}" ]] && return 0
        [[ -n "$geo_r1" && "$v" == "${geo_r1,,}" ]] && return 0
        [[ -n "$geo_r2" && "$v" == "${geo_r2,,}" ]] && return 0
        [[ -n "$geo_co" && "$v" == "${geo_co,,}" ]] && return 0
        # Reject single-token WHOIS handles (e.g. ORG-XX-123, NET1) or strings leaking the masked 3rd octet
        if [[ $FULL_IP -eq 0 ]]; then
            [[ "$raw_v" =~ ^[A-Za-z0-9]+(-[A-Za-z0-9]+)+$ ]] && return 0
            [[ -n "$ip_oct3" && "$raw_v" =~ (^|[^0-9])${ip_oct3}([^0-9]|$) ]] && return 0
        fi
        case "$v" in
            tokyo|osaka|hong\ kong|singapore|london|frankfurt|amsterdam|seoul|taipei|sydney|paris|new\ york|los\ angeles|san\ jose|dallas|chicago|miami|seattle|customer|customer\ prefix|end\ user|end-user|allocated*|assigned*|subnet|static|dynamic|broadband|proxy-registered*)
                return 0 ;;
        esac
        return 1
    }

    asn=$(kv_get "$dir/pfxhist" "auth_asn")
    [[ -z "$asn" ]] && asn=$(kv_get "$dir/ipforai" "asn")
    [[ -z "$asn" ]] && asn=$(kv_get "$dir/ippure" "asn")
    org=""
    local rdap_as_org ripe_as_org org_cand
    rdap_as_org=$(kv_get "$dir/pfxhist" "rdap_as_org")
    ripe_as_org=$(kv_get "$dir/pfxhist" "ripe_as_org")
    for org_cand in \
        "$rdap_as_org" \
        "$ripe_as_org" \
        "$(kv_get "$dir/ipforai" "as_org")" \
        "$(kv_get "$dir/ippure" "org")" \
        "$(kv_get "$dir/ipforai" "org")"; do
        if ! is_bad_org_name "$org_cand"; then
            org="$org_cand"
            break
        fi
    done

    lat=$(kv_get "$dir/ipforai" "lat")
    [[ -z "$lat" ]] && lat=$(kv_get "$dir/ippure" "lat")
    lon=$(kv_get "$dir/ipforai" "lon")
    [[ -z "$lon" ]] && lon=$(kv_get "$dir/ippure" "lon")
    post=$(kv_get "$dir/ippure" "post")
    [[ -z "$post" ]] && post=$(kv_get "$dir/ipforai" "post")
    tz=$(kv_get "$dir/ipforai" "tz")
    [[ -z "$tz" ]] && tz=$(kv_get "$dir/ippure" "tz")

    cc="$cc_primary"
    local rir_cc rdap_cc w_cc sub_reg_cc reg_disp=""
    rir_cc=$(kv_get "$dir/pfxhist" "rir_cc")
    rdap_cc=$(kv_get "$dir/pfxhist" "rdap_cc")
    w_cc=$(kv_get "$dir/pfxhist" "w_cc")
    sub_reg_cc="${rdap_cc:-$w_cc}"
    [[ "$sub_reg_cc" == "EU" || "$sub_reg_cc" == "ZZ" ]] && sub_reg_cc=""
    if [[ "$rir_cc" == "EU" || "$rir_cc" == "ZZ" ]]; then
        rir_cc="$sub_reg_cc"
    fi
    reg_cc="${rir_cc:-$sub_reg_cc}"
    [[ -z "$reg_cc" ]] && reg_cc=$(kv_get "$dir/ipforai" "reg_cc")
    [[ -z "$reg_cc" ]] && reg_cc="$cc"

    local region_disp city_disp
    if [[ "$LANG_CODE" == "cn" ]]; then
        region_disp=$(kv_get "$dir/ipforai" "region_zh")
        city_disp=$(kv_get "$dir/ipforai" "city_zh")
        [[ -z "$region_disp" ]] && region_disp=$(kv_get "$dir/ipforai" "region_en")
        [[ -z "$region_disp" ]] && region_disp=$(kv_get "$dir/ippure" "region")
        if [[ -z "$(kv_get "$dir/ipforai" "region_zh")" && -z "$city_disp" ]]; then
            city_disp=$(kv_get "$dir/ipforai" "city_en")
            [[ -z "$city_disp" ]] && city_disp=$(kv_get "$dir/ippure" "city")
        fi
        country_name=$(kv_get "$dir/ipforai" "country_zh")
        [[ -z "$country_name" && -n "$cc" ]] && country_name=$(iso2_to_display_name "$cc")
    else
        region_disp=$(kv_get "$dir/ipforai" "region_en")
        [[ -z "$region_disp" ]] && region_disp=$(kv_get "$dir/ippure" "region")
        city_disp=$(kv_get "$dir/ipforai" "city_en")
        [[ -z "$city_disp" ]] && city_disp=$(kv_get "$dir/ippure" "city")
        country_name=$(kv_get "$dir/ipforai" "country_en")
        [[ -z "$country_name" && -n "$cc" ]] && country_name=$(iso2_to_display_name "$cc")
    fi
    [[ -n "$reg_cc" ]] && reg_name=$(iso2_to_display_name "$reg_cc")
    if [[ -n "$reg_cc" ]]; then
        reg_disp="[${reg_cc}]${reg_name}"
        if [[ -n "$rir_cc" && -n "$sub_reg_cc" && "$rir_cc" != "$sub_reg_cc" ]]; then
            local sub_reg_name
            sub_reg_name=$(iso2_to_display_name "$sub_reg_cc")
            if [[ "$LANG_CODE" == "cn" ]]; then
                reg_disp="[${rir_cc}]${reg_name} (子网:[${sub_reg_cc}]${sub_reg_name})"
            else
                reg_disp="[${rir_cc}]${reg_name} (Sub:[${sub_reg_cc}]${sub_reg_name})"
            fi
        fi
    fi

    city_str=""
    [[ -n "$region_disp" ]] && city_str="$region_disp"
    if [[ -n "$city_disp" && "$city_disp" != "$region_disp" ]]; then
        [[ -n "$city_str" ]] && city_str+=", "
        city_str+="$city_disp"
    fi
    if [[ -n "$post" ]]; then
        [[ -n "$city_str" ]] && city_str+=", "
        city_str+="$post"
    fi

    dms=$(generate_dms "$lat" "$lon")
    map_url=""
    [[ -n "$lat" && -n "$lon" ]] && map_url="https://maps.google.com/?q=${lat},${lon}"

    # Google & Meta Geo
    local gem_cc="" gem_loc="" meta_cc="" meta_name=""
    if [[ -f "$dir/a_gemini" ]]; then
        IFS='|' read -r _ gem_cc _ gem_loc <"$dir/a_gemini"
    fi
    if [[ -z "$gem_loc" && -f "$dir/m_youtube" ]]; then
        local yt_st="" yt_cc=""
        IFS='|' read -r yt_st yt_cc _ _ <"$dir/m_youtube"
        if [[ "$yt_st" == "cn" || -n "$yt_cc" ]]; then
            gem_cc="${yt_cc:-CN}"
            gem_loc="$(LANG_CODE="en" iso2_to_display_name "$gem_cc") (YouTube)"
        fi
    fi
    if [[ -f "$dir/a_meta" ]]; then
        IFS='|' read -r _ meta_cc _ _ <"$dir/a_meta"
        [[ -n "$meta_cc" ]] && meta_name=$(iso2_to_display_name "$meta_cc")
    fi

    # Native vs Broadcast (Authoritative RIR primary/subnet country vs actual GeoIP country)
    local ippure_bcast ipforai_route auth_status_chk is_native=1
    ippure_bcast=$(kv_get "$dir/ippure" "is_bcast")
    ipforai_route=$(kv_get "$dir/ipforai" "route_type")
    auth_status_chk="$(kv_get "$dir/pfxhist" "rdap_type") $(kv_get "$dir/pfxhist" "w_status")"
    if [[ "$ipforai_route" == "anycast_likely" || "${auth_status_chk^^}" == *"ANYCAST"* ]]; then
        is_native=0
    elif [[ -n "$rir_cc" || -n "$sub_reg_cc" ]]; then
        if [[ -n "$rir_cc" && -n "$cc" && "$rir_cc" != "$cc" ]]; then
            is_native=0
        elif [[ -n "$sub_reg_cc" && -n "$cc" && "$sub_reg_cc" != "$cc" ]]; then
            is_native=0
        fi
    else
        if [[ "$ippure_bcast" == "true" || "$ipforai_route" == "geo_mismatch" ]]; then
            is_native=0
        elif [[ -n "$cc" && -n "$reg_cc" && "$cc" != "$reg_cc" && "$ippure_bcast" != "false" ]]; then
            is_native=0
        fi
    fi

    local dual_isp ippure_res net_type
    dual_isp=$(kv_get "$dir/ipforai" "dual_isp")
    ippure_res=$(kv_get "$dir/ippure" "is_res")
    net_type=$(kv_get "$dir/ipforai" "net_type")

    # Pre-extract multi-DB usage/company types & server risk flags for cross-validated ownership voting
    local u_ippure u_ipforai u_ipreg raw_px_usage u_px u_ipinfo u_ipapi
    u_ippure=$(kv_get "$dir/ippure" "utype")
    u_ipforai=$(kv_get "$dir/ipforai" "access_type")
    [[ -z "$u_ipforai" || "$u_ipforai" == "unknown" ]] && u_ipforai=$(kv_get "$dir/ipforai" "net_type")
    [[ "$net_type" == *"_proxy"* ]] && u_ipforai="$net_type"
    u_ipreg=$(kv_get "$dir/ipregistry" "utype")
    raw_px_usage=$(kv_get "$dir/ipforai" "px_usage")
    u_px="$raw_px_usage"
    [[ -z "$u_px" ]] && u_px=$(kv_get "$dir/ipforai" "as_cat")
    u_ipinfo=$(kv_get "$dir/ipinfo" "utype")
    u_ipapi=$(kv_get "$dir/ipapicom" "utype")

    local c_ipforai c_ipreg c_ipinfo c_ipq
    c_ipforai=$(kv_get "$dir/ipforai" "as_cat")
    c_ipreg=$(kv_get "$dir/ipregistry" "ctype")
    c_ipinfo=$(kv_get "$dir/ipinfo" "ctype")
    c_ipq=$(kv_get "$dir/ipquery" "ctype")

    local ai_px_num ai_px_type ai_threat ai_proxy="false" ai_tor="false" ai_vpn="false" ai_srv="false" ai_abuse="false" ai_bot="false"
    ai_px_num=$(kv_get "$dir/ipforai" "px_is_proxy")
    ai_px_type=$(kv_get "$dir/ipforai" "px_type")
    ai_threat=$(kv_get "$dir/ipforai" "px_threat")
    if [[ -z "$(kv_get "$dir/ipforai" "cc")" ]]; then
        ai_proxy=""; ai_tor=""; ai_vpn=""; ai_srv=""; ai_abuse=""; ai_bot=""
    else
        [[ "$ai_px_num" != "0" && -n "$ai_px_num" ]] && ai_proxy="true"
        [[ "$ai_px_type" == "TOR" || "$net_type" == "tor_exit" ]] && ai_tor="true"
        [[ "$ai_px_type" == "VPN" || "$net_type" == "vpn_proxy" ]] && ai_vpn="true"
        [[ "$ai_px_type" == "DCH" || "$u_ipforai" == "datacenter"* || "$u_ipforai" == "public_cloud" ]] && ai_srv="true"
        [[ -n "$ai_threat" && "$ai_threat" != "-" ]] && ai_abuse="true"
        [[ "$ai_px_type" == "SES" || "$net_type" == *"crawler"* ]] && ai_bot="true"
    fi

    local res_use_votes=0 host_use_votes=0 com_isp_votes=0 com_host_votes=0 srv_yes_votes=0 srv_no_votes=0 u_tok c_tok s_tok
    _is_isp_type() {
        case "${1,,}" in
            isp|residential|lineisp|consumer*|fixed_broadband|isp_network|mobile|wireless|mob|cellular|mobile_carrier) return 0 ;;
            *) return 1 ;;
        esac
    }
    _is_host_type() {
        case "${1,,}" in
            hosting|dch|datacenter*|server|public_cloud|cloud|cdn|content*|spider|ses|crawler|bot*|proxy|vpn*|tor*|*_proxy) return 0 ;;
            *) return 1 ;;
        esac
    }
    for u_tok in "$u_ippure" "$u_ipforai" "$u_ipreg" "$raw_px_usage" "$u_ipinfo" "$u_ipapi"; do
        if _is_isp_type "$u_tok"; then
            ((res_use_votes++))
        elif _is_host_type "$u_tok"; then
            ((host_use_votes++))
        fi
    done
    for c_tok in "$u_ippure" "$c_ipforai" "$c_ipreg" "$c_ipforai" "$c_ipinfo" "$c_ipq"; do
        if _is_isp_type "$c_tok"; then
            ((com_isp_votes++))
        elif _is_host_type "$c_tok"; then
            ((com_host_votes++))
        fi
    done
    local dual_pair_hits=0
    _is_isp_type "$u_ipinfo" && _is_isp_type "$c_ipinfo" && ((dual_pair_hits++))
    _is_isp_type "$u_ipreg" && _is_isp_type "$c_ipreg" && ((dual_pair_hits++))

    for s_tok in \
        "$ai_srv" \
        "$(kv_get "$dir/ipregistry" "srv")" \
        "$(kv_get "$dir/scamalytics" "srv")" \
        "$(kv_get "$dir/ipwhois" "srv")" \
        "$(kv_get "$dir/ipinfo" "srv")" \
        "$(kv_get "$dir/ipquery" "srv")" \
        "$(kv_get "$dir/ipapicom" "srv")"; do
        if [[ "$s_tok" == "true" ]]; then
            ((srv_yes_votes++))
        elif [[ "$s_tok" == "false" ]]; then
            ((srv_no_votes++))
        fi
    done

    # L2 Subnet Organization / Leasing Platform & Prefix History
    local rdap_rir rdap_pfx rdap_type rdap_org_strict rdap_org_admin rdap_ip_mnts rdap_as_mnts rdap_reg_date
    local bgp_pfx w_pfx w_netname w_org_strict w_descr w_status w_mnt w_date irr_descr rir rir_pfx_raw rir_date bgp_hops_data as_reg
    local auth_lease_matched auth_lease_name auth_lease_mnt auth_lease_pfx
    local sub_org sub_pfx sub_cat sub_src lease_matched lease_name lease_mnt lease_pfx

    rdap_rir=$(kv_get "$dir/pfxhist" "rdap_rir")
    rdap_pfx=$(kv_get "$dir/pfxhist" "rdap_pfx")
    rdap_type=$(kv_get "$dir/pfxhist" "rdap_type")
    rdap_org_strict=$(kv_get "$dir/pfxhist" "rdap_org_strict")
    rdap_org_admin=$(kv_get "$dir/pfxhist" "rdap_org_admin")
    rdap_ip_mnts=$(kv_get "$dir/pfxhist" "rdap_ip_mnts")
    rdap_as_mnts=$(kv_get "$dir/pfxhist" "rdap_as_mnts")
    rdap_reg_date=$(kv_get "$dir/pfxhist" "rdap_reg_date")
    as_reg=$(kv_get "$dir/pfxhist" "as_reg")
    [[ -z "$as_reg" ]] && as_reg=$(kv_get "$dir/ipforai" "as_reg")

    bgp_pfx=$(kv_get "$dir/pfxhist" "bgp_pfx")
    w_pfx=$(kv_get "$dir/pfxhist" "w_pfx")
    w_netname=$(kv_get "$dir/pfxhist" "w_netname")
    w_org_strict=$(kv_get "$dir/pfxhist" "w_org_strict")
    w_descr=$(kv_get "$dir/pfxhist" "w_descr")
    w_status=$(kv_get "$dir/pfxhist" "w_status")
    w_mnt=$(kv_get "$dir/pfxhist" "w_mnt")
    w_date=$(kv_get "$dir/pfxhist" "w_date")
    irr_descr=$(kv_get "$dir/pfxhist" "irr_descr")
    rir=$(kv_get "$dir/pfxhist" "rir")
    rir_pfx_raw=$(kv_get "$dir/pfxhist" "rir_pfx")
    rir_date=$(kv_get "$dir/pfxhist" "rir_date")
    bgp_hops_data=$(kv_get "$dir/pfxhist" "bgp_hops_data")
    bgp_hops_data="${bgp_hops_data//__NOW__/${L[s1_now_tag]}}"

    auth_lease_matched=$(kv_get "$dir/pfxhist" "auth_lease_matched")
    auth_lease_name=$(kv_get "$dir/pfxhist" "auth_lease_name")
    auth_lease_mnt=$(kv_get "$dir/pfxhist" "auth_lease_mnt")
    auth_lease_pfx=$(kv_get "$dir/pfxhist" "auth_lease_pfx")

    sub_org=$(kv_get "$dir/ipforai" "sub_org")
    sub_pfx=$(kv_get "$dir/ipforai" "sub_pfx")
    if [[ "$LANG_CODE" == "cn" ]]; then
        sub_cat=$(kv_get "$dir/ipforai" "sub_cat_zh")
    else
        sub_cat=$(kv_get "$dir/ipforai" "sub_cat_en")
    fi
    sub_src=$(kv_get "$dir/ipforai" "sub_src")

    if [[ "$auth_lease_matched" == "true" && -n "$auth_lease_name" ]]; then
        lease_matched="true"
        lease_name="$auth_lease_name"
        lease_mnt="$auth_lease_mnt"
        lease_pfx="$auth_lease_pfx"
    else
        lease_matched=$(kv_get "$dir/ipforai" "lease_matched")
        lease_name=$(kv_get "$dir/ipforai" "lease_name")
        lease_mnt=$(kv_get "$dir/ipforai" "lease_mnt")
        lease_pfx=$(kv_get "$dir/ipforai" "lease_pfx")
    fi

    local has_res_signal=0 is_majority_host=0 ownership_attr="hosting"
    if ((res_use_votes > 0)) || [[ "$ippure_res" == "true" || "$net_type" == "consumer_isp_likely" ]]; then
        has_res_signal=1
    fi
    if ((host_use_votes > res_use_votes)) || \
       ((host_use_votes == res_use_votes && host_use_votes > 0 && com_host_votes > com_isp_votes)) || \
       ((srv_yes_votes > 0 && srv_yes_votes >= srv_no_votes && host_use_votes >= 1)) || \
       [[ "$lease_matched" == "true" && ( $host_use_votes -ge 1 || $com_host_votes -ge 1 || $srv_yes_votes -ge 1 ) ]]; then
        is_majority_host=1
    fi
    if [[ "$lease_matched" != "true" && $is_majority_host -eq 0 ]] && ((com_isp_votes > com_host_votes)) && \
       { [[ "$dual_isp" == "dual_isp" ]] || { [[ -z "$dual_isp" ]] && ((dual_pair_hits >= 2 || (dual_pair_hits >= 1 && res_use_votes > host_use_votes))); }; }; then
        ownership_attr="dual_isp"
    elif [[ $has_res_signal -eq 1 && $is_majority_host -eq 0 ]] && ((res_use_votes > host_use_votes || srv_no_votes > srv_yes_votes)); then
        ownership_attr="isp"
    elif [[ "$dual_isp" == "single_isp_hosting" ]] || { [[ "$lease_matched" == "true" ]] && _is_isp_type "$c_ipforai"; }; then
        ownership_attr="single_isp_hosting"
    else
        ownership_attr="hosting"
    fi

    local shared_mnt_org=""
    if [[ -n "$rdap_as_org" && -n "$rdap_ip_mnts" && -n "$rdap_as_mnts" ]]; then
        local -a ip_m_arr=()
        local im
        IFS=',' read -r -a ip_m_arr <<<"$rdap_ip_mnts"
        for im in "${ip_m_arr[@]}"; do
            if [[ -n "$im" && ",${rdap_as_mnts}," == *",${im},"* ]]; then
                shared_mnt_org="$rdap_as_org"
                break
            fi
        done
    fi

    local l2_pfx_raw="${rdap_pfx:-${w_pfx:-${auth_lease_pfx:-${bgp_pfx:-${sub_pfx:-$lease_pfx}}}}}"
    local l2_pfx
    l2_pfx=$(mask_prefix "$l2_pfx_raw")
    local l2_org="" l2_cand
    for l2_cand in "$rdap_org_strict" "$w_org_strict" "$w_descr" "$shared_mnt_org" "$rdap_org_admin" "$irr_descr" "$sub_org"; do
        if ! is_bad_org_name "$l2_cand"; then
            l2_org="$l2_cand"
            break
        fi
    done
    if [[ $FULL_IP -eq 0 && -n "$l2_org" ]]; then
        l2_org=$(printf '%s' "$l2_org" | sed -E 's/([0-9]{1,3}\.[0-9]{1,3})\.[0-9]{1,3}\.[0-9]{1,3}/\1.*.*/g')
    fi

    local l2_meta="" eff_rir="${rdap_rir:-$rir}" auth_st="${rdap_type:-$w_status}" st_lbl=""
    if [[ -n "$auth_st" ]]; then
        case "${auth_st^^}" in
            *SUB-ALLOCATED*)
                [[ "$LANG_CODE" == "cn" ]] && st_lbl="二级划拨" || st_lbl="Sub-Allocated" ;;
            *ASSIGNED*PI*)
                [[ "$LANG_CODE" == "cn" ]] && st_lbl="独立指派" || st_lbl="Assigned-PI" ;;
            *ANYCAST*)
                [[ "$LANG_CODE" == "cn" ]] && st_lbl="任播指派" || st_lbl="Anycast" ;;
            *NON-PORTABLE*)
                [[ "$LANG_CODE" == "cn" ]] && st_lbl="非便携分配" || st_lbl="Non-Portable" ;;
            *ASSIGNED*|*ASSIGNMENT*)
                [[ "$LANG_CODE" == "cn" ]] && st_lbl="终端指派" || st_lbl="Assigned" ;;
            *ALLOCATED*|*ALLOCATION*)
                [[ "$LANG_CODE" == "cn" ]] && st_lbl="一级分配" || st_lbl="Allocated" ;;
            *LEGACY*)
                [[ "$LANG_CODE" == "cn" ]] && st_lbl="历史遗留段" || st_lbl="Legacy" ;;
        esac
    fi
    if [[ -n "$st_lbl" && -n "$eff_rir" ]]; then
        l2_meta="${st_lbl}/${eff_rir}"
    elif [[ -n "$st_lbl" ]]; then
        l2_meta="$st_lbl"
    elif [[ -n "$sub_cat" && -n "$sub_src" ]]; then
        l2_meta="${sub_cat}/${sub_src^^}"
    elif [[ $FULL_IP -eq 1 ]]; then
        if [[ -n "$w_netname" && -n "$w_mnt" && "${w_mnt,,}" != "${lease_mnt,,}" ]]; then
            l2_meta="${w_netname} · ${w_mnt}"
        elif [[ -n "$w_netname" ]]; then
            l2_meta="${w_netname}"
        elif [[ -n "$w_mnt" && "${w_mnt,,}" != "${lease_mnt,,}" ]]; then
            l2_meta="${w_mnt}"
        fi
    fi

    local s1_pad_w=16
    [[ "$LANG_CODE" == "en" ]] && s1_pad_w=20
    local s1_val_w=$((72 - s1_pad_w))

    local l2_base="" l2_plain=""
    [[ -n "$l2_pfx" ]] && l2_base="$l2_pfx"
    if [[ -n "$l2_org" ]]; then
        [[ -n "$l2_base" ]] && l2_base+=" · "
        l2_base+="$l2_org"
    fi
    if [[ -n "$l2_meta" && "$l2_meta" != "$l2_org" ]]; then
        l2_base+=" (${l2_meta})"
    fi
    l2_plain="$l2_base"
    local lease_tag_txt=""
    if [[ "$lease_matched" == "true" && -n "$lease_name" ]]; then
        if [[ $FULL_IP -eq 1 && -n "$lease_mnt" ]]; then
            lease_tag_txt="${L[s1_lease_tag]}: ${lease_name} · ${lease_mnt}"
            if (($(display_width " ${lease_tag_txt} ") > s1_val_w)); then
                lease_tag_txt="${L[s1_lease_tag]}: ${lease_name}"
            fi
        else
            lease_tag_txt="${L[s1_lease_tag]}: ${lease_name}"
        fi
        if (($(display_width " ${lease_tag_txt} ") > s1_val_w)); then
            lease_tag_txt="$(wrap_text_cols $((s1_val_w - 4)) "$lease_tag_txt" | head -n 1).."
        fi
        [[ -n "$l2_plain" ]] && l2_plain+=" [${lease_tag_txt}]" || l2_plain="[${lease_tag_txt}]"
    fi

    # Build Prefix History with masked RIR/WHOIS/BGP subnets & 48-col wrapped lines
    local rir_pfx_disp=""
    [[ -n "$rir_pfx_raw" ]] && rir_pfx_disp=$(mask_prefix "$rir_pfx_raw")
    local sub_upd_date="$w_date"
    if [[ -n "$rdap_reg_date" && ( -z "$sub_upd_date" || "$rdap_reg_date" > "$sub_upd_date" ) ]]; then
        sub_upd_date="$rdap_reg_date"
    fi
    local alloc_line="" sub_upd_line="" hist_plain=""
    if [[ -n "$eff_rir" && -n "$rir_date" ]]; then
        if [[ -n "$rir_pfx_disp" ]]; then
            alloc_line="${eff_rir}${L[s1_alloc_tag]} ${rir_pfx_disp} (${rir_date})"
        else
            alloc_line="${eff_rir}${L[s1_alloc_tag]}(${rir_date})"
        fi
    elif [[ -n "$sub_upd_date" ]]; then
        alloc_line="WHOIS${l2_pfx:+ $l2_pfx} (${sub_upd_date})"
    elif [[ -n "$as_reg" && ${#as_reg} -ge 7 ]]; then
        alloc_line="ASN(${as_reg:0:7})"
    fi

    if [[ -n "$eff_rir" && -n "$rir_date" && -n "$sub_upd_date" && "$sub_upd_date" > "$rir_date" ]]; then
        if [[ "$LANG_CODE" == "cn" ]]; then
            sub_upd_line="子网更新${l2_pfx:+ $l2_pfx} (${sub_upd_date})"
        else
            sub_upd_line="Sub-Update${l2_pfx:+ $l2_pfx} (${sub_upd_date})"
        fi
    elif [[ -n "$eff_rir" && -n "$rir_date" && -n "$l2_pfx" && -n "$rir_pfx_disp" && "$l2_pfx" != "$rir_pfx_disp" ]]; then
        if [[ "$LANG_CODE" == "cn" ]]; then
            sub_upd_line="子网划拨 ${l2_pfx}${sub_upd_date:+ ($sub_upd_date)}"
        else
            sub_upd_line="Sub-Prefix ${l2_pfx}${sub_upd_date:+ ($sub_upd_date)}"
        fi
    fi

    local -a hist_lines=() plain_bgp_parts=()
    if [[ -n "$alloc_line" && -n "$sub_upd_line" ]] && (($(display_width "${alloc_line} · ${sub_upd_line}") <= s1_val_w)); then
        hist_lines+=("${alloc_line} · ${sub_upd_line}")
        hist_plain="${alloc_line} · ${sub_upd_line}"
    else
        [[ -n "$alloc_line" ]] && { hist_lines+=("$alloc_line"); hist_plain="$alloc_line"; }
        if [[ -n "$sub_upd_line" ]]; then
            hist_lines+=("$sub_upd_line")
            [[ -n "$hist_plain" ]] && hist_plain+=" · ${sub_upd_line}" || hist_plain="$sub_upd_line"
        fi
    fi

    if [[ -n "$bgp_hops_data" ]]; then
        local -a raw_hop_entries=()
        IFS=';' read -r -a raw_hop_entries <<<"$bgp_hops_data"
        local last_mpfx="" hop_idx=0 h_entry raw_hp hop_txt mpfx
        for h_entry in "${raw_hop_entries[@]}"; do
            [[ -z "$h_entry" ]] && continue
            raw_hp="${h_entry%%|*}"
            hop_txt="${h_entry#*|}"
            mpfx=""
            [[ -n "$raw_hp" ]] && mpfx=$(mask_prefix "$raw_hp")
            [[ -z "$mpfx" ]] && mpfx="${l2_pfx:-$rir_pfx_disp}"
            if [[ -n "$mpfx" && "$mpfx" != "$last_mpfx" ]]; then
                if [[ "$LANG_CODE" == "cn" ]]; then
                    hist_lines+=("__SUB__:路由子网 ${mpfx}：")
                else
                    hist_lines+=("__SUB__:BGP Subnet ${mpfx}:")
                fi
                last_mpfx="$mpfx"
            fi
            if ((hop_idx == 0)); then
                [[ -n "$last_mpfx" ]] && hist_lines+=("  ${hop_txt}") || hist_lines+=("${hop_txt}")
            else
                [[ -n "$last_mpfx" ]] && hist_lines+=("  -> ${hop_txt}") || hist_lines+=("-> ${hop_txt}")
            fi
            plain_bgp_parts+=("${mpfx:+[$mpfx] }${hop_txt}")
            ((hop_idx++))
        done
    fi

    if ((${#plain_bgp_parts[@]} > 0)); then
        local joined_hops
        joined_hops=$(printf '%s -> ' "${plain_bgp_parts[@]}")
        joined_hops="${joined_hops% -> }"
        [[ -n "$hist_plain" ]] && hist_plain+=" | "
        hist_plain+="$joined_hops"
    fi

    # ---------------- Build ANSI Report ----------------
    local report
    report=$(
        # Header
        printf '%72s\n' '' | tr ' ' '#'
        local head_lbl="${L[head_title]}"
        if (($(display_width "${head_lbl}${ip_disp} (IPv${stack})") > 72)); then
            head_lbl="${L[head_title_short]}"
        fi
        center_line_72 "${Font_B}${head_lbl}${Font_Cyan}${ip_disp} (IPv${stack})${Font_Suffix}"
        center_line_72 "${L[head_time]}  ${L[head_ver]}"
        if [[ -n "$PROJECT_URL" ]]; then
            center_line_72 "${L[head_repo_lbl]}${Font_Cyan}${PROJECT_URL}${Font_Suffix}"
        fi
        printf '%72s\n' '' | tr ' ' '#'

        # Section 1: Basic Information
        print_section_header "${L[s1_title]}"
        if [[ -n "$asn" ]]; then
            printf "${Font_Cyan}%s${Font_Green}AS%s${Font_Suffix}\n" "${L[s1_asn]}" "$asn"
            [[ -n "$org" ]] && print_s1_wrapped "${L[s1_org]}" "$org" "$Font_Green"
        else
            printf "${Font_Cyan}%s${Font_Yellow}%s${Font_Suffix}\n" "${L[s1_asn]}" "${L[s1_noasn]}"
        fi
        if [[ -n "$l2_base" || -n "$lease_tag_txt" ]]; then
            local l2_org_full="${l2_org}${l2_meta:+ ($l2_meta)}"
            local l2_w badge_w=0 pfx_w=0
            l2_w=$(display_width "$l2_base")
            [[ -n "$l2_pfx" ]] && pfx_w=$(display_width "$l2_pfx")
            [[ -n "$lease_tag_txt" ]] && badge_w=$(display_width " ${lease_tag_txt} ")
            if [[ -n "$l2_base" && -n "$lease_tag_txt" ]]; then
                if ((l2_w + 1 + badge_w <= s1_val_w)); then
                    printf "${Font_Cyan}%s${Font_Green}%s${Font_Suffix} ${Back_Yellow}${Font_White}${Font_B} %s ${Font_Suffix}\n" \
                        "${L[s1_l2]}" "$l2_base" "$lease_tag_txt"
                elif [[ -n "$l2_pfx" && -n "$l2_org_full" ]] && ((pfx_w + 1 + badge_w <= s1_val_w)); then
                    printf "${Font_Cyan}%s${Font_Green}%s${Font_Suffix} ${Back_Yellow}${Font_White}${Font_B} %s ${Font_Suffix}\n" \
                        "${L[s1_l2]}" "$l2_pfx" "$lease_tag_txt"
                    print_s1_wrapped "" "$l2_org_full" "$Font_Green"
                else
                    print_s1_wrapped "${L[s1_l2]}" "$l2_base" "$Font_Green"
                    printf "%*s${Back_Yellow}${Font_White}${Font_B} %s ${Font_Suffix}\n" "$s1_pad_w" "" "$lease_tag_txt"
                fi
            elif [[ -n "$l2_base" ]]; then
                if [[ -n "$l2_pfx" && -n "$l2_org_full" ]] && ((l2_w > s1_val_w)); then
                    print_s1_wrapped "${L[s1_l2]}" "$l2_pfx" "$Font_Green"
                    print_s1_wrapped "" "$l2_org_full" "$Font_Green"
                else
                    print_s1_wrapped "${L[s1_l2]}" "$l2_base" "$Font_Green"
                fi
            else
                printf "${Font_Cyan}%s${Back_Yellow}${Font_White}${Font_B} %s ${Font_Suffix}\n" "${L[s1_l2]}" "$lease_tag_txt"
            fi
        fi
        if ((${#hist_lines[@]} > 0)); then
            local h_idx hl_raw h_lbl
            for ((h_idx = 0; h_idx < ${#hist_lines[@]}; h_idx++)); do
                hl_raw="${hist_lines[h_idx]}"
                h_lbl=""
                ((h_idx == 0)) && h_lbl="${L[s1_hist]}"
                if [[ "$hl_raw" == __SUB__:* ]]; then
                    print_s1_wrapped "$h_lbl" "${hl_raw#__SUB__:}" "$Font_Cyan"
                else
                    print_s1_wrapped "$h_lbl" "$hl_raw" "$Font_Green" "" 1
                fi
            done
        fi
        [[ -n "$reg_disp" ]] && print_s1_wrapped "${L[s1_reg]}" "$reg_disp" "$Font_Green"
        [[ -n "$cc" ]] && print_s1_wrapped "${L[s1_country]}" "[${cc}]${country_name}" "$Font_Green"
        if [[ -n "$gem_loc" ]]; then
            if [[ "$gem_cc" == "CN" && "$cc" != "CN" ]]; then
                print_s1_wrapped "${L[s1_ggeo]}" "[${gem_cc}] ${gem_loc}" "${Font_Red}${Font_B}"
            elif [[ -n "$gem_cc" && -n "$cc" && "$gem_cc" != "$cc" ]]; then
                case "$gem_cc" in
                    CN|HK|MO|RU|BY|IR|KP|SY|CU)
                        print_s1_wrapped "${L[s1_ggeo]}" "[${gem_cc}] ${gem_loc}" "${Font_Red}${Font_B}" ;;
                    *)
                        print_s1_wrapped "${L[s1_ggeo]}" "[${gem_cc}] ${gem_loc}" "$Font_Yellow" ;;
                esac
            else
                print_s1_wrapped "${L[s1_ggeo]}" "[${gem_cc:-?}] ${gem_loc}" "$Font_Green"
            fi
        fi
        if [[ -n "$meta_cc" ]]; then
            if [[ "$meta_cc" == "CN" && "$cc" != "CN" ]]; then
                print_s1_wrapped "${L[s1_mgeo]}" "[${meta_cc}]${meta_name}" "${Font_Red}${Font_B}"
            elif [[ -n "$cc" && "$meta_cc" != "$cc" ]]; then
                case "$meta_cc" in
                    CN|HK|MO|RU|BY|IR|KP|SY|CU)
                        print_s1_wrapped "${L[s1_mgeo]}" "[${meta_cc}]${meta_name}" "${Font_Red}${Font_B}" ;;
                    *)
                        print_s1_wrapped "${L[s1_mgeo]}" "[${meta_cc}]${meta_name}" "$Font_Yellow" ;;
                esac
            else
                print_s1_wrapped "${L[s1_mgeo]}" "[${meta_cc}]${meta_name}" "$Font_Green"
            fi
        fi
        [[ -n "$city_str" ]] && print_s1_wrapped "${L[s1_city]}" "$city_str" "$Font_Green"
        [[ -n "$tz" ]] && print_s1_wrapped "${L[s1_tz]}" "$tz" "$Font_Green"
        [[ -n "$dms" ]] && print_s1_wrapped "${L[s1_loc]}" "$dms" "$Font_Green"
        [[ -n "$map_url" ]] && print_s1_wrapped "${L[s1_map]}" "$map_url" "$Font_Green"

        # IP Attributes Badges
        printf "${Font_Cyan}%s${Font_Suffix}" "${L[s1_attr]}"
        if [[ $is_native -eq 1 ]]; then
            printf "${Back_Green}${Font_White}${Font_B}%s${Font_Suffix} " "${L[s1_native]}"
        else
            printf "${Back_Red}${Font_White}${Font_B}%s${Font_Suffix} " "${L[s1_bcast]}"
        fi
        case "$ownership_attr" in
            dual_isp)           printf "${Back_Green}${Font_White}${Font_B}%s${Font_Suffix}" "${L[s1_dual_isp]}" ;;
            isp)                printf "${Back_Green}${Font_White}${Font_B}%s${Font_Suffix}" "${L[s1_isp]}" ;;
            single_isp_hosting) printf "${Back_Yellow}${Font_White}${Font_B}%s${Font_Suffix}" "${L[s1_single_host]}" ;;
            *)                  printf "${Back_Red}${Font_White}${Font_B}%s${Font_Suffix}" "${L[s1_hosting]}" ;;
        esac
        printf "\n"

        # Section 2: IP Type Attributes (11-col label + 6 * 10-col cells = 71 cols)
        print_section_header "${L[s2_title]}"
        printf "${Font_Cyan}%s${Font_I}%s%s%s%s%s%s${Font_Suffix}\n" \
            "${L[s2_db]}" \
            "$(center_ascii "IPPure" 10)" \
            "$(center_ascii "IPForAI" 10)" \
            "$(center_ascii "ipregistry" 10)" \
            "$(center_ascii "IP2Proxy" 10)" \
            "$(center_ascii "IPinfo" 10)" \
            "$(center_ascii "ip-api" 10)"
        printf "${Font_Cyan}%s${Font_Suffix}%b%b%b%b%b%b\n" \
            "${L[s2_use]}" \
            "$(type_badge "$u_ippure")" \
            "$(type_badge "$u_ipforai")" \
            "$(type_badge "$u_ipreg")" \
            "$(type_badge "$u_px")" \
            "$(type_badge "$u_ipinfo")" \
            "$(type_badge "$u_ipapi")"
        printf "${Font_Cyan}%s${Font_Suffix}%b%b%b%b%b%b\n" \
            "${L[s2_com]}" \
            "$(type_badge "$u_ippure")" \
            "$(type_badge "$c_ipforai")" \
            "$(type_badge "$c_ipreg")" \
            "$(type_badge "$c_ipforai")" \
            "$(type_badge "$c_ipinfo")" \
            "$(type_badge "$c_ipq")"

        # Section 3: Risk Score
        print_section_header "${L[s3_title]}"
        printf "%b\n" "${L[s3_range]}"

        local s_ippure s_scam s_env s_ipq
        s_ippure=$(kv_get "$dir/ippure" "score")
        if [[ "$s_ippure" =~ ^[0-9]+$ ]]; then
            local r_lbl="${L[r_low]}"
            ((s_ippure < 10)) && r_lbl="${L[r_vlow]}"
            ((s_ippure >= 25 && s_ippure < 55)) && r_lbl="${L[r_med]}"
            ((s_ippure >= 55 && s_ippure < 80)) && r_lbl="${L[r_high]}"
            ((s_ippure >= 80)) && r_lbl="${L[r_vhigh]}"
            render_score_bar "IPPure" "$s_ippure" "$s_ippure" 25 55 100 8 "$r_lbl"
        fi

        s_scam=$(kv_get "$dir/scamalytics" "score")
        if [[ "$s_scam" =~ ^[0-9]+$ ]]; then
            local r_lbl="${L[r_low]}"
            ((s_scam < 10)) && r_lbl="${L[r_vlow]}"
            ((s_scam >= 20 && s_scam < 60)) && r_lbl="${L[r_med]}"
            ((s_scam >= 60 && s_scam < 90)) && r_lbl="${L[r_high]}"
            ((s_scam >= 90)) && r_lbl="${L[r_vhigh]}"
            render_score_bar "Scamalytics" "$s_scam" "$s_scam" 20 60 100 13 "$r_lbl"
        fi

        s_env=$(kv_get "$dir/ipforai" "env_score")
        if [[ "$s_env" =~ ^[0-9]+$ ]]; then
            local s_risk=$((100 - s_env))
            ((s_risk < 0)) && s_risk=0
            local r_lbl="${L[r_low]}"
            ((s_risk <= 10)) && r_lbl="${L[r_vlow]}"
            ((s_risk >= 20 && s_risk <= 50)) && r_lbl="${L[r_med]}"
            ((s_risk > 50 && s_risk < 80)) && r_lbl="${L[r_high]}"
            ((s_risk >= 80)) && r_lbl="${L[r_vhigh]}"
            render_score_bar "IPForAI" "$s_risk" "$s_risk" 20 55 100 9 "$r_lbl"
        fi

        s_ipq=$(kv_get "$dir/ipquery" "score")
        if [[ "$s_ipq" =~ ^[0-9]+$ ]]; then
            local r_lbl="${L[r_low]}"
            ((s_ipq == 0)) && r_lbl="${L[r_vlow]}"
            ((s_ipq >= 25 && s_ipq < 65)) && r_lbl="${L[r_med]}"
            ((s_ipq >= 65 && s_ipq < 85)) && r_lbl="${L[r_high]}"
            ((s_ipq >= 85)) && r_lbl="${L[r_vhigh]}"
            render_score_bar "IPQuery" "$s_ipq" "$s_ipq" 25 65 100 9 "$r_lbl"
        fi

        # Section 4: Risk Factors (8-col label + 7 multi-factor DBs = 72 cols)
        local -a f_names=("IPForAI" "ipregistry" "Scamalytics" "IPWHOIS" "IPinfo" "IPQuery" "ip-api")
        local -a f_widths=(8 11 12 9 8 8 8)

        print_factor_row() {
            local row_lbl="$1"
            shift
            local -a vals=("$@")
            printf "${Font_Cyan}%s${Font_Suffix}" "$row_lbl"
            local i w v cell_w=4 pad_l pad_r
            for ((i = 0; i < 7; i++)); do
                w=${f_widths[i]}
                v="${vals[i]}"
                pad_l=$(((w - cell_w) / 2))
                pad_r=$((w - cell_w - pad_l))
                printf "%*s" "$pad_l" ""
                if [[ "$v" == "true" ]]; then
                    printf "%b" "${L[f_yes]}"
                elif [[ "$v" == "false" ]]; then
                    printf "%b" "${L[f_no]}"
                elif [[ ${#v} -eq 2 ]]; then
                    printf "${Font_Green}[%s]${Font_Suffix}" "$v"
                else
                    printf "%b" "${L[f_na]}"
                fi
                printf "%*s" "$pad_r" ""
            done
            printf "\n"
        }

        print_section_header "${L[s4_title]}"
        printf "${Font_Cyan}%s${Font_I}" "${L[s4_db]}"
        local idx
        for ((idx = 0; idx < 7; idx++)); do
            printf "%s" "$(center_ascii "${f_names[idx]}" "${f_widths[idx]}")"
        done
        printf "${Font_Suffix}\n"

        print_factor_row "${L[s4_cc]}" \
            "$(kv_get "$dir/ipforai" "cc")" "$(kv_get "$dir/ipregistry" "cc")" \
            "$(kv_get "$dir/scamalytics" "cc")" "$(kv_get "$dir/ipwhois" "cc")" "$(kv_get "$dir/ipinfo" "cc")" \
            "$(kv_get "$dir/ipquery" "cc")" "$(kv_get "$dir/ipapicom" "cc")"
        print_factor_row "${L[s4_proxy]}" \
            "$ai_proxy" "$(kv_get "$dir/ipregistry" "proxy")" \
            "$(kv_get "$dir/scamalytics" "proxy")" "$(kv_get "$dir/ipwhois" "proxy")" "$(kv_get "$dir/ipinfo" "proxy")" \
            "$(kv_get "$dir/ipquery" "proxy")" "$(kv_get "$dir/ipapicom" "proxy")"
        print_factor_row "${L[s4_tor]}" \
            "$ai_tor" "$(kv_get "$dir/ipregistry" "tor")" \
            "$(kv_get "$dir/scamalytics" "tor")" "$(kv_get "$dir/ipwhois" "tor")" "$(kv_get "$dir/ipinfo" "tor")" \
            "$(kv_get "$dir/ipquery" "tor")" ""
        print_factor_row "${L[s4_vpn]}" \
            "$ai_vpn" "$(kv_get "$dir/ipregistry" "vpn")" \
            "$(kv_get "$dir/scamalytics" "vpn")" "$(kv_get "$dir/ipwhois" "vpn")" "$(kv_get "$dir/ipinfo" "vpn")" \
            "$(kv_get "$dir/ipquery" "vpn")" ""
        print_factor_row "${L[s4_srv]}" \
            "$ai_srv" "$(kv_get "$dir/ipregistry" "srv")" \
            "$(kv_get "$dir/scamalytics" "srv")" "$(kv_get "$dir/ipwhois" "srv")" "$(kv_get "$dir/ipinfo" "srv")" \
            "$(kv_get "$dir/ipquery" "srv")" "$(kv_get "$dir/ipapicom" "srv")"
        print_factor_row "${L[s4_abuse]}" \
            "$ai_abuse" "$(kv_get "$dir/ipregistry" "abuse")" \
            "$(kv_get "$dir/scamalytics" "abuse")" "" "" "" ""
        print_factor_row "${L[s4_bot]}" \
            "$ai_bot" "" \
            "$(kv_get "$dir/scamalytics" "bot")" "" "" "" ""

        # Section 5: Streaming & AI Services Unlock Check
        render_media_matrix() {
            local show_method="$1" prefix="$2"
            shift 2
            # Remaining args: pairs of "file_key:DisplayLabel"
            local -a items=("$@")
            local total=${#items[@]}
            local offset=0
            while ((offset < total)); do
                if ((offset > 0)); then
                    local sub_rule="" sr_i
                    for ((sr_i = 0; sr_i < 62; sr_i++)); do sub_rule+="─"; done
                    printf "%9s${Font_D}%s${Font_Suffix}\n" "" "$sub_rule"
                fi
                local -a chunk=("${items[@]:offset:7}")
                printf "${Font_Cyan}%s${Font_I}" "${L[s5_svc]}"
                local it lbl
                for it in "${chunk[@]}"; do
                    lbl="${it#*:}"
                    printf "%s " "$(center_ascii "$lbl" 8)"
                done
                printf "${Font_Suffix}\n"

                printf "${Font_Cyan}%s${Font_Suffix}" "${L[s5_st]}"
                for it in "${chunk[@]}"; do
                    local fk="${it%%:*}" st="bad"
                    [[ -f "$dir/${prefix}${fk}" ]] && IFS='|' read -r st _ _ _ <"$dir/${prefix}${fk}"
                    media_badge "$st"
                done
                printf "\n"

                printf "${Font_Cyan}%s${Font_Green}" "${L[s5_loc]}"
                for it in "${chunk[@]}"; do
                    local fk="${it%%:*}" st="" reg=""
                    [[ -f "$dir/${prefix}${fk}" ]] && IFS='|' read -r st reg _ _ <"$dir/${prefix}${fk}"
                    if [[ "$st" == "cn" ]]; then
                        printf "${Font_Red}%s${Font_Green}" "$(fmt_region_cell "CN")"
                    else
                        fmt_region_cell "$reg"
                    fi
                done
                printf "${Font_Suffix}\n"

                if [[ "$show_method" == "1" ]]; then
                    printf "${Font_Cyan}%s${Font_Suffix}" "${L[s5_type]}"
                    for it in "${chunk[@]}"; do
                        local fk="${it%%:*}" mth=""
                        [[ -f "$dir/${prefix}${fk}" ]] && IFS='|' read -r _ _ mth _ <"$dir/${prefix}${fk}"
                        media_badge "$mth"
                    done
                    printf "\n"
                fi
                offset=$((offset + 7))
            done
        }

        print_section_header "${L[s5_title]}"
        printf "${Font_Cyan}${Font_B}%s${Font_Suffix}\n" "${L[s5_global]}"
        render_media_matrix 1 "m_" \
            "tiktok:TikTok" "disney:Disney+" "netflix:Netflix" "youtube:YouTube" \
            "amazon:AmazonPV" "spotify:Spotify" "reddit:Reddit"

        printf "${Font_Cyan}${Font_B}%s${Font_Suffix}\n" "${L[s5_ai]}"
        render_media_matrix 1 "a_" \
            "chatgpt:ChatGPT" "claude:Claude" "gemini:Gemini" "grok:Grok" "meta:MetaAI"

        if ((${#REG_KEYS[@]} > 0)); then
            printf "${Font_Cyan}${Font_B}%s%s]${Font_Suffix}\n" "${L[s5_reg_prefix]}" "$REG_SUITE_TITLE"
            local -a reg_pairs=()
            local r_i
            for ((r_i = 0; r_i < ${#REG_KEYS[@]}; r_i++)); do
                reg_pairs+=("${REG_KEYS[r_i]}:${REG_LABELS[r_i]}")
            done
            render_media_matrix 1 "reg_" "${reg_pairs[@]}"
        fi

        # Section 6: Email Connectivity & Multi-Site Mail IP Reputation (omitted cleanly when skipped)
        if [[ $SKIP_MAIL -eq 0 ]]; then
            local s6_body
            s6_body=$(
                local s6_pad_w=16
                [[ "$LANG_CODE" == "en" ]] && s6_pad_w=20
                local s6_max_w=$((72 - s6_pad_w))

                local mail_st="block" listen_note="" p25_txt=""
                [[ -f "$dir/mail_local" ]] && mail_st=$(cat "$dir/mail_local")
                [[ -f "$dir/mail_listen" ]] && listen_note="${L[s6_p25_listen]}"

                if [[ "$mail_st" != "http_proxy" && "$mail_st" != "skip" ]]; then
                    case "$mail_st" in
                        "ok")         p25_txt="${L[s6_p25_ok]}" ;;
                        "reject")     p25_txt="${L[s6_p25_rej]}" ;;
                        "proxy_deny") p25_txt="${L[s6_p25_px_no]}"; listen_note="" ;;
                        *)            p25_txt="${L[s6_p25_no]}" ;;
                    esac
                    if [[ -n "$listen_note" ]] && (($(display_width "$p25_txt") + $(display_width "$listen_note") > s6_max_w)); then
                        printf "${Font_Cyan}%s${Font_Suffix}%b\n%*s%b\n" "${L[s6_p25]}" "$p25_txt" "$s6_pad_w" "" "${listen_note# }"
                    else
                        printf "${Font_Cyan}%s${Font_Suffix}%b%b\n" "${L[s6_p25]}" "$p25_txt" "$listen_note"
                    fi

                    # Direct MX port 25 matrix
                    local any_mx_conn=0 entry name st
                    for entry in "${MAIL_PROVIDERS[@]}"; do
                        name="${entry%%:*}"
                        st=""
                        [[ -f "$dir/smtp_$name" ]] && st=$(cat "$dir/smtp_$name")
                        [[ "$st" == "ok" || "$st" == "reject" ]] && any_mx_conn=1
                    done
                    if [[ $any_mx_conn -eq 1 ]]; then
                        printf "${Font_Cyan}%s${Font_Suffix}" "${L[s6_conn]}"
                        local mx_cur_w=0 mx_bw mx_badge
                        for entry in "${MAIL_PROVIDERS[@]}"; do
                            name="${entry%%:*}"
                            st="block"
                            [[ -f "$dir/smtp_$name" ]] && st=$(cat "$dir/smtp_$name")
                            mx_bw=$((${#name} + 1))
                            case "$st" in
                                ok)     mx_badge="+${Back_Green}${Font_White}${Font_B}${name}${Font_Suffix}" ;;
                                reject) mx_badge="!${Back_Yellow}${Font_White}${Font_B}${name}${Font_Suffix}" ;;
                                *)      mx_badge="-${Back_Red}${Font_White}${Font_B}${name}${Font_Suffix}" ;;
                            esac
                            if ((mx_cur_w > 0 && mx_cur_w + 1 + mx_bw > s6_max_w)); then
                                printf "\n%*s" "$s6_pad_w" ""
                                mx_cur_w=0
                            elif ((mx_cur_w > 0)); then
                                printf " "
                                ((mx_cur_w += 1))
                            fi
                            printf "%b" "$mx_badge"
                            ((mx_cur_w += mx_bw))
                        done
                        printf "\n"
                    else
                        printf "${Font_Cyan}%s%b${Font_Suffix}\n" "${L[s6_conn]}" "${L[s6_unreach]}"
                    fi
                fi

                # FCrDNS / rDNS validation line (result only, never exposes raw PTR hostname)
                if [[ "$mail_st" != "skip" && -f "$dir/mail_fcrdns" ]]; then
                    local fc_st
                    IFS='|' read -r fc_st _ <"$dir/mail_fcrdns"
                    printf "${Font_Cyan}%s${Font_Suffix}" "${L[s6_rdns]}"
                    if [[ "$LANG_CODE" == "en" ]]; then
                        case "$fc_st" in
                            pass)         printf "${Font_Green}Pass (FCrDNS forward & reverse verified)${Font_Suffix}\n" ;;
                            dyn)          printf "${Font_Yellow}Generic/Dynamic PTR (FCrDNS OK, spam risk)${Font_Suffix}\n" ;;
                            mismatch_dyn) printf "${Font_Yellow}Generic PTR & Forward Mismatch${Font_Suffix}\n" ;;
                            mismatch)     printf "${Font_Yellow}Unverified (PTR exists, forward A/AAAA mismatch)${Font_Suffix}\n" ;;
                            *)            printf "${Font_Red}Missing PTR (Direct Port 25 mail likely rejected)${Font_Suffix}\n" ;;
                        esac
                    else
                        case "$fc_st" in
                            pass)         printf "${Font_Green}通过（PTR 正反向解析闭环）${Font_Suffix}\n" ;;
                            dyn)          printf "${Font_Yellow}受限（正反向闭环，但属动态/泛解析特征）${Font_Suffix}\n" ;;
                            mismatch_dyn) printf "${Font_Yellow}未闭环（泛解析特征且正向未指回本 IP）${Font_Suffix}\n" ;;
                            mismatch)     printf "${Font_Yellow}未闭环（存在 PTR 记录，但正向未指回本 IP）${Font_Suffix}\n" ;;
                            *)            printf "${Font_Red}缺失（无 PTR 记录，Gmail/Outlook 直投易拒收）${Font_Suffix}\n" ;;
                        esac
                    fi
                fi

                # Multi-Website Mail IP Reputation Summary (72-col wrapped)
                if [[ "$stack" == "4" && "$mail_st" != "skip" ]]; then
                    local -a web_badges=() web_widths=()
                    add_web_badge() {
                        local bg="$1" txt="$2"
                        web_badges+=("${bg}${Font_White}${Font_B} ${txt} ${Font_Suffix}")
                        web_widths+=("$((${#txt} + 2))")
                    }

                    local sh_drop
                    sh_drop=$(kv_get "$dir/ipforai" "sh_drop")
                    if [[ "$sh_drop" == "true" ]]; then
                        add_web_badge "$Back_Red" "Spamhaus:DROP"
                    elif [[ -f "$dir/web_spamhaus" ]]; then
                        local sh_st sh_tag
                        IFS='|' read -r sh_st sh_tag <"$dir/web_spamhaus"
                        case "$sh_st" in
                            clean)  add_web_badge "$Back_Green" "Spamhaus:OK" ;;
                            pbl)    add_web_badge "$Back_Yellow" "Spamhaus:${sh_tag}" ;;
                            listed) add_web_badge "$Back_Red" "Spamhaus:${sh_tag}" ;;
                        esac
                    fi
                    if [[ -f "$dir/web_blocklistde" ]]; then
                        local b_r
                        IFS='|' read -r _ b_r <"$dir/web_blocklistde"
                        if [[ "${b_r:-0}" == "0" ]]; then
                            add_web_badge "$Back_Green" "Blocklist.de:0"
                        else
                            add_web_badge "$Back_Red" "Blocklist.de:${b_r}"
                        fi
                    fi
                    if [[ -f "$dir/web_sfs" ]]; then
                        local s_ap s_fr
                        IFS='|' read -r s_ap s_fr <"$dir/web_sfs"
                        if [[ "${s_ap:-0}" == "0" ]]; then
                            add_web_badge "$Back_Green" "StopForumSpam:0"
                        else
                            add_web_badge "$Back_Red" "StopForumSpam:${s_fr}"
                        fi
                    fi
                    if [[ -f "$dir/web_mxtoolbox" ]]; then
                        local m_l m_t m_names
                        IFS='|' read -r m_l m_t m_names <"$dir/web_mxtoolbox"
                        if [[ "$m_l" == "0" ]]; then
                            add_web_badge "$Back_Green" "MXToolbox:0/${m_t}"
                        else
                            local m_txt="MXToolbox:${m_l}/${m_t}"
                            if [[ -n "$m_names" ]]; then
                                local -a mn_arr=()
                                IFS=',' read -r -a mn_arr <<<"$m_names"
                                local m_kept="" m_idx m_rem cand_txt
                                for ((m_idx = 0; m_idx < ${#mn_arr[@]}; m_idx++)); do
                                    m_rem=$((${#mn_arr[@]} - m_idx))
                                    local next_part="${m_kept:+${m_kept},}${mn_arr[m_idx]}"
                                    local tail_tag=""
                                    ((m_rem > 1)) && tail_tag=",+$((m_rem - 1))"
                                    cand_txt="MXToolbox:${m_l}/${m_t}(${next_part}${tail_tag})"
                                    if ((${#cand_txt} + 2 <= s6_max_w)); then
                                        m_kept="$next_part"
                                    else
                                        break
                                    fi
                                done
                                local used_cnt=0
                                if [[ -n "$m_kept" ]]; then
                                    local tmp_c="${m_kept//[^,]/}"
                                    used_cnt=$((${#tmp_c} + 1))
                                fi
                                local left_cnt=$((${#mn_arr[@]} - used_cnt))
                                if ((used_cnt > 0 && left_cnt > 0)); then
                                    m_txt="MXToolbox:${m_l}/${m_t}(${m_kept},+${left_cnt})"
                                elif ((used_cnt > 0)); then
                                    m_txt="MXToolbox:${m_l}/${m_t}(${m_kept})"
                                fi
                            fi
                            add_web_badge "$Back_Red" "$m_txt"
                        fi
                    fi
                    if ((${#web_badges[@]} > 0)); then
                        printf "${Font_Cyan}%s${Font_Suffix}" "${L[s6_webs]}"
                        local wb_i wb_cur_w=0 wb_w
                        for ((wb_i = 0; wb_i < ${#web_badges[@]}; wb_i++)); do
                            wb_w=${web_widths[wb_i]}
                            if ((wb_cur_w > 0 && wb_cur_w + 1 + wb_w > s6_max_w)); then
                                printf "\n%*s" "$s6_pad_w" ""
                                wb_cur_w=0
                            elif ((wb_cur_w > 0)); then
                                printf " "
                                ((wb_cur_w += 1))
                            fi
                            printf "%b" "${web_badges[wb_i]}"
                            ((wb_cur_w += wb_w))
                        done
                        printf "\n"
                    fi

                    local bl_t=0 bl_c=0 bl_m=0 bl_b=0
                    local -a bl_hits=()
                    local bf bst bname
                    for bf in "$dir"/bl_*; do
                        [[ -f "$bf" ]] || continue
                        ((bl_t++))
                        IFS='|' read -r bst bname <"$bf"
                        case "$bst" in
                            clean)  ((bl_c++)) ;;
                            marked) ((bl_m++)) ;;
                            listed) ((bl_b++)); bl_hits+=("$bname") ;;
                        esac
                    done
                    if ((bl_t > 0)); then
                        printf "${Font_Cyan}%s%b%d${Font_Suffix}   %b%d${Font_Suffix}   %b%d${Font_Suffix}   %b%d${Font_Suffix}\n" \
                            "${L[s6_dnsbl]}" "${L[s6_bl_total]}" "$bl_t" "${L[s6_bl_clean]}" "$bl_c" \
                            "${L[s6_bl_mark]}" "$bl_m" "${L[s6_bl_hit]}" "$bl_b"
                        if ((${#bl_hits[@]} > 0)); then
                            printf "${Font_Cyan}%s${Font_Red}" "${L[s6_bl_hits_lbl]}"
                            local hit_i hit_cur_w=0 hit_item hit_sep
                            for ((hit_i = 0; hit_i < ${#bl_hits[@]}; hit_i++)); do
                                hit_item="${bl_hits[hit_i]}"
                                hit_sep=""
                                ((hit_i < ${#bl_hits[@]} - 1)) && hit_sep=","
                                if ((hit_cur_w > 0 && hit_cur_w + 2 + ${#hit_item} + ${#hit_sep} > s6_max_w)); then
                                    printf "\n%*s" "$s6_pad_w" ""
                                    hit_cur_w=0
                                elif ((hit_cur_w > 0)); then
                                    printf "  "
                                    ((hit_cur_w += 2))
                                fi
                                printf "%s%s" "$hit_item" "$hit_sep"
                                ((hit_cur_w += ${#hit_item} + ${#hit_sep}))
                            done
                            printf "${Font_Suffix}\n"
                        fi
                    fi
                fi
            )
            if [[ -n "$s6_body" ]]; then
                print_section_header "${L[s6_title]}"
                printf "%s\n" "$s6_body"
            fi
        fi

        printf '%72s\n' '' | tr ' ' '='
    )

    # ---------------- Ephemeral Per-Stack SVG->PNG Generation & Upload ----------------
    local report_body="$report"
    local img_url=""
    if [[ $UPLOAD_IMG -eq 1 ]]; then
        if [[ $FULL_IP -eq 1 ]]; then
            if [[ "$LANG_CODE" == "en" ]]; then
                echo -e "${Font_Yellow}WARNING: --upload-img with -f will publish your full unmasked IP to public third-party image hosts!${Font_Suffix}" >&2
            else
                echo -e "${Font_Yellow}警告：同时使用 --upload-img 与 -f 会将完整未脱敏 IP 上传至公共第三方图床！${Font_Suffix}" >&2
            fi
        fi
        start_spinner "$ip_disp" "${L[prog_img]}" 96
        local tmp_svg="$dir/report_v${stack}.svg"
        render_report_svg "IPv${stack} · ${ip_disp}" "$tmp_svg" <<<"$report_body"
        img_url=$(upload_report_image "$tmp_svg")
        rm -f "$tmp_svg" "${tmp_svg%.svg}.png"
        stop_spinner
        if [[ -n "$img_url" ]]; then
            report+=$'\n'"$(printf "${Font_Cyan}%s${Font_Green}%s${Font_Suffix}" "${L[img_url]}" "$img_url")"
        fi
    fi

    # ---------------- Build Structured JSON ----------------
    local json_obj
    json_obj=$(
        build_media_json() {
            local prefix="$1"; shift
            local -a pairs=("$@")
            local first=1 it fk lbl st reg mth ext
            printf "{"
            for it in "${pairs[@]}"; do
                fk="${it%%:*}"; lbl="${it#*:}"
                st=""; reg=""; mth=""; ext=""
                [[ -f "$dir/${prefix}${fk}" ]] && IFS='|' read -r st reg mth ext <"$dir/${prefix}${fk}"
                [[ $first -eq 1 ]] && first=0 || printf ","
                jq -cn --arg k "$lbl" --arg st "$st" --arg reg "$reg" --arg mth "$mth" --arg ext "$ext" \
                    '{($k): {status: $st, region: (if $reg=="" then null else $reg end), method: (if $mth=="" then null else $mth end), detail: (if $ext=="" then null else $ext end)}}' | sed 's/^{//;s/}$//'
            done
            printf "}"
        }

        local g_json a_json r_json="{}"
        g_json=$(build_media_json "m_" "tiktok:TikTok" "disney:DisneyPlus" "netflix:Netflix" "youtube:YouTube" "amazon:AmazonPrimeVideo" "spotify:Spotify" "reddit:Reddit")
        a_json=$(build_media_json "a_" "chatgpt:ChatGPT" "claude:Claude" "gemini:Gemini" "grok:Grok" "meta:MetaAI")
        if ((${#REG_KEYS[@]} > 0)); then
            local -a r_pairs=() i
            for ((i = 0; i < ${#REG_KEYS[@]}; i++)); do
                r_pairs+=("${REG_KEYS[i]}:${REG_LABELS[i]}")
            done
            r_json=$(build_media_json "reg_" "${r_pairs[@]}")
        fi

        local bl_t=0 bl_c=0 bl_m=0 bl_b=0 bf bst
        for bf in "$dir"/bl_*; do
            [[ -f "$bf" ]] || continue
            ((bl_t++))
            IFS='|' read -r bst _ <"$bf"
            case "$bst" in clean) ((bl_c++)) ;; marked) ((bl_m++)) ;; listed) ((bl_b++)) ;; esac
        done

        jq -cn \
            --arg ver "$SCRIPT_VERSION" \
            --arg project_url "$PROJECT_URL" \
            --arg time "${L[head_time_raw]}" \
            --arg ip "$ip_disp" \
            --arg stack "IPv${stack}" \
            --arg img_url "$img_url" \
            --arg asn "$asn" \
            --arg org "$org" \
            --arg prefix_assign "$l2_plain" \
            --arg lease_platform "$lease_name" \
            --arg prefix_history "$hist_plain" \
            --arg city "$city_str" \
            --arg cc "$cc" \
            --arg reg_cc "$reg_cc" \
            --arg tz "$tz" \
            --arg ggeo "$gem_loc" \
            --arg gcc "$gem_cc" \
            --arg mcc "$meta_cc" \
            --arg mcountry "$meta_name" \
            --argjson native "$([[ $is_native -eq 1 ]] && echo true || echo false)" \
            --arg ownership "$ownership_attr" \
            --argjson skip_mail "$SKIP_MAIL" \
            --arg s_ippure "$(kv_get "$dir/ippure" "score")" \
            --arg s_scam "$(kv_get "$dir/scamalytics" "score")" \
            --arg s_ipforai_env "$(kv_get "$dir/ipforai" "env_score")" \
            --arg s_ipquery "$(kv_get "$dir/ipquery" "score")" \
            --arg reg_suite "$suite" \
            --arg mail_p25 "$([[ -f "$dir/mail_local" ]] && cat "$dir/mail_local" || echo "")" \
            --arg mail_fcrdns "$([[ -f "$dir/mail_fcrdns" ]] && cut -d'|' -f1 <"$dir/mail_fcrdns" || echo "")" \
            --argjson global_media "$g_json" \
            --argjson ai_services "$a_json" \
            --argjson regional_media "$r_json" \
            --argjson bl_total "$bl_t" \
            --argjson bl_clean "$bl_c" \
            --argjson bl_marked "$bl_m" \
            --argjson bl_listed "$bl_b" \
            '{
                head: ({ version: $ver } + (if $project_url=="" then {} else { projectUrl: $project_url } end) + { time: $time, ip: $ip, stack: $stack, imageUrl: (if $img_url=="" then null else $img_url end) }),
                basic: {
                    asn: (if $asn=="" then null else ("AS"+$asn) end),
                    organization: (if $org=="" then null else $org end),
                    prefixAssignment: (if $prefix_assign=="" then null else $prefix_assign end),
                    leasePlatform: (if $lease_platform=="" then null else $lease_platform end),
                    prefixHistory: (if $prefix_history=="" then null else $prefix_history end),
                    city: (if $city=="" then null else $city end),
                    countryCode: (if $cc=="" then null else $cc end),
                    registeredCountryCode: (if $reg_cc=="" then null else $reg_cc end),
                    timezone: (if $tz=="" then null else $tz end),
                    googleGeo: (if $ggeo=="" then null else { location: $ggeo, countryCode: $gcc } end),
                    metaGeo: (if $mcc=="" then null else { countryCode: $mcc, country: $mcountry } end),
                    isNative: $native,
                    ownership: (if $ownership=="" then null else $ownership end)
                },
                scores: {
                    ippureFraudScore: (if $s_ippure=="" then null else ($s_ippure|tonumber) end),
                    scamalyticsScore: (if $s_scam=="" then null else ($s_scam|tonumber) end),
                    ipforaiRiskScore: (if $s_ipforai_env=="" then null else ([0, (100 - ($s_ipforai_env|tonumber))] | max) end),
                    ipqueryRiskScore: (if $s_ipquery=="" then null else ($s_ipquery|tonumber) end)
                },
                unlock: {
                    global: $global_media,
                    ai: $ai_services,
                    regionalSuite: (if $reg_suite=="NONE" then null else $reg_suite end),
                    regional: (if $reg_suite=="NONE" then null else $regional_media end)
                },
                mail: (if $skip_mail == 1 then null else {
                    port25Outbound: (if ($mail_p25=="" or $mail_p25=="skip" or $mail_p25=="http_proxy") then null else $mail_p25 end),
                    fcrdns: (if $mail_fcrdns=="" then null else $mail_fcrdns end),
                    dnsbl: (if $bl_total == 0 then null else {
                        checked: $bl_total,
                        clean: $bl_clean,
                        marked: $bl_marked,
                        listed: $bl_listed
                    } end)
                } end)
            }'
    )
    JSON_REPORTS+=("$json_obj")

    if [[ $MODE_JSON -eq 0 ]]; then
        printf "%s\n\n" "$report"
    fi

    if [[ $MODE_OUTPUT -eq 1 ]]; then
        case "$OUTPUT_FILE" in
            *.[aA][nN][sS][iI])
                printf "%s\n\n" "$report" >>"$OUTPUT_FILE" ;;
            *.[jJ][sS][oO][nN])
                : ;; # Written once at end for valid combined JSON
            *.[sS][vV][gG])
                local svg_out="$OUTPUT_FILE"
                if [[ $HAS_V4 -eq 1 && $CHECK_V4 -eq 1 && $HAS_V6 -eq 1 && $CHECK_V6 -eq 1 ]]; then
                    local svg_ext="${OUTPUT_FILE##*.}"
                    local svg_base="${OUTPUT_FILE%.*}"
                    svg_out="${svg_base}_v${stack}.${svg_ext}"
                    [[ -f "$OUTPUT_FILE" && ! -s "$OUTPUT_FILE" ]] && rm -f "$OUTPUT_FILE"
                fi
                render_report_svg "IPv${stack} · ${ip_disp}" "$svg_out" <<<"$report_body" ;;
            *)
                printf "%s\n\n" "$report" | sed -E $'s/\x1b\\[[0-9;]*[a-zA-Z]//g' >>"$OUTPUT_FILE" ;;
        esac
    fi
}

# ----------------------------- CLI Parsing & Main -----------------------------
parse_args() {
    local -a args=()
    local arg
    for arg in "$@"; do
        case "$arg" in
            --no-img|--no-image) UPLOAD_IMG=0 ;;
            --upload-img|--upload-image) UPLOAD_IMG=1 ;;
            --allow-http) ALLOW_HTTP=1 ;;
            --help) show_help ;;
            *) args+=("$arg") ;;
        esac
    done
    ((${#args[@]} == 0)) && return 0
    OPTIND=1
    while getopts ":46fhi:jl:no:x:yEIR:S" opt "${args[@]}"; do
        case "$opt" in
            4)
                if [[ $CHECK_V4 -eq 0 ]]; then init_lang; echo -e "${Font_Red}${L[err_param]}${Font_Suffix}" >&2; exit 4; fi
                CHECK_V6=0 ;;
            6)
                if [[ $CHECK_V6 -eq 0 ]]; then init_lang; echo -e "${Font_Red}${L[err_param]}${Font_Suffix}" >&2; exit 6; fi
                CHECK_V4=0 ;;
            f) FULL_IP=1 ;;
            h) show_help ;;
            i)
                if [[ -z "$OPTARG" || "$OPTARG" == -* || "$OPTARG" =~ [[:space:]] ]]; then
                    init_lang; echo -e "${Font_Red}${Font_B}${L[err_param]}${Font_Suffix}" >&2; exit 1
                fi
                USE_NIC="$OPTARG" ;;
            j) MODE_JSON=1 ;;
            l)
                case "${OPTARG,,}" in
                    cn|zh*) LANG_CODE="cn" ;;
                    *) LANG_CODE="en" ;;
                esac ;;
            n) MODE_NO_DEP=1 ;;
            o)
                MODE_OUTPUT=1
                OUTPUT_FILE="$OPTARG" ;;
            x) setup_proxy "$OPTARG" ;;
            y) MODE_YES_DEP=1 ;;
            E) LANG_CODE="en" ;;
            I) UPLOAD_IMG=0 ;;
            R) REGION_OPT="$OPTARG" ;;
            S) SKIP_MAIL=1 ;;
            *)
                init_lang
                echo -e "${Font_Red}${Font_B}${L[err_param]}${Font_Suffix}" >&2
                exit 1 ;;
        esac
    done
}

main() {
    parse_args "$@"
    init_lang
    ensure_dependencies

    if [[ $MODE_OUTPUT -eq 1 ]]; then
        if [[ -e "$OUTPUT_FILE" ]]; then
            echo -e "${Font_Red}${Font_B}${L[err_out_exists]}${Font_Suffix}" >&2
            exit 10
        fi
        if ! touch "$OUTPUT_FILE" 2>/dev/null; then
            echo -e "${Font_Red}${Font_B}${L[err_out_write]}${Font_Suffix}" >&2
            exit 11
        fi
    fi

    WORK_ROOT=$(mktemp -d 2>/dev/null || mktemp -d -t ipquality.XXXXXX)

    detect_egress_ips

    if [[ -n "$USE_NIC" && $HAS_V4 -eq 0 && $HAS_V6 -eq 0 ]]; then
        echo -e "${Font_Red}${Font_B}${L[err_nic]}${Font_Suffix}" >&2
        exit 7
    fi
    if [[ -n "$RAW_PROXY" && $HAS_V4 -eq 0 && $HAS_V6 -eq 0 ]]; then
        echo -e "${Font_Red}${Font_B}${L[err_proxy]}${Font_Suffix}" >&2
        exit 8
    fi
    if [[ $CHECK_V4 -eq 1 && $CHECK_V6 -eq 0 && $HAS_V4 -eq 0 ]]; then
        echo -e "${Font_Red}${Font_B}${L[err_v4]}${Font_Suffix}" >&2
        exit 40
    fi
    if [[ $CHECK_V6 -eq 1 && $CHECK_V4 -eq 0 && $HAS_V6 -eq 0 ]]; then
        echo -e "${Font_Red}${Font_B}${L[err_v6]}${Font_Suffix}" >&2
        exit 60
    fi
    if [[ $HAS_V4 -eq 0 && $HAS_V6 -eq 0 ]]; then
        echo -e "${Font_Red}${Font_B}${L[err_net]}${Font_Suffix}" >&2
        exit 1
    fi

    [[ $HAS_V4 -eq 1 && $CHECK_V4 -eq 1 ]] && inspect_ip "$IPV4" 4
    [[ $HAS_V6 -eq 1 && $CHECK_V6 -eq 1 ]] && inspect_ip "$IPV6" 6

    if [[ $MODE_JSON -eq 1 || ( $MODE_OUTPUT -eq 1 && "$OUTPUT_FILE" =~ \.[jJ][sS][oO][nN]$ ) ]]; then
        local combined_json
        if ((${#JSON_REPORTS[@]} == 1)); then
            combined_json="${JSON_REPORTS[0]}"
        else
            combined_json=$(printf '%s\n' "${JSON_REPORTS[@]}" | jq -s '.')
        fi
        [[ $MODE_JSON -eq 1 ]] && printf "%s\n" "$combined_json"
        if [[ $MODE_OUTPUT -eq 1 && "$OUTPUT_FILE" =~ \.[jJ][sS][oO][nN]$ ]]; then
            printf "%s\n" "$combined_json" >"$OUTPUT_FILE"
        fi
    fi
}

main "$@"
