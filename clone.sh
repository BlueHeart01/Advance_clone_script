#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────
#  BlueHeart Advance Clone Script
#  Modern pure-Bash TUI for setting up Xiaomi redwood trees,
#  Dolby, vendor branch matching, Android 16 rollback & ROM config.
#  Run from your ROM source root: bash clone.sh [--dry-run]
# ──────────────────────────────────────────────────────────────────

set -uo pipefail
export GIT_TERMINAL_PROMPT=0   # never hang on a hidden credential prompt

SCRIPT_VERSION="2.0"

# ─── Repositories ─────────────────────────────────────────────────
GH="https://github.com/BlueHeart01"

KEYS_REPO="$GH/keys.git"
POS_KEYS_REPO="$GH/POS-keys.git"

DEVICE_REPO="$GH/android_device_xiaomi_redwood.git"
VENDOR_REPO="$GH/android_vendor_xiaomi_redwood.git"
DOLBY_REPO="$GH/redwood_hardware_dolby.git"

# Fixed extras: "repo url|destination"
EXTRA_REPOS=(
    "$GH/android_hardware_xiaomi.git|hardware/xiaomi"
    "$GH/vendor_bcr.git|vendor/bcr"
    "$GH/android_packages_apps_ViPER4AndroidFX.git|packages/apps/ViPER4AndroidFX"
)

# ─── Selectable kernel / camera / dolby ───────────────────────────
# Kernel & Camera entries: "label|repo url|destination"
KERNEL_OPTIONS=(
    "Kernel 5.4|$GH/device_xiaomi_redwood-scarlet-kernel.git|device/xiaomi/redwood-kernel"
    "Kernel 6.18|$GH/device_xiaomi_redwood-kernel-6.18.git|device/xiaomi/redwood-kernel-6.18"
)
CAMERA_OPTIONS=(
    "Default camera|$GH/vendor_xiaomi_redwood-miuicamera.git|vendor/xiaomi/redwood-miuicamera"
    "6.1 camera|$GH/redwood_miuicamera-6.git|vendor/xiaomi/redwood-miuicamera"
)
# Dolby entries: "label|branch|repo url|destination"
DOLBY_OPTIONS=(
    "Moto Dolby + DV|moto/dolby-dolbyvision|$DOLBY_REPO|hardware/dolby"
    "Xiaomi Dolby|xiaomi/dolby|$DOLBY_REPO|hardware/dolby"
    "Xiaomi Dolby + DV|xiaomi/dolby-dolbyvision|$DOLBY_REPO|hardware/dolby"
    "Skip|||hardware/dolby"
)

# ─── Android 16 rollback & auto-matching ──────────────────────────
# When the chosen device tree branch contains any of these keywords
# (case-insensitive), the vendor branch picker auto-matches & pins
# $A16_VENDOR_BRANCH first instead of defaulting to the A17 branch.
A16_MATCH_KEYWORDS=(lunaris sixteen a16 16qpr)

A16_DEVICE_PATH="device/xiaomi/redwood"
A16_DEVICE_REVERTS=(
    bf1b647c41032bf2d3fa378d3fce298b3d96e8c7
    36581bbb1551cc52d81233fa5fc37a384679efc9
    d9edd86c478fc751e82cf21e2c8b454911af9843
    cd7a9be50d7665000821d5c006999b2704469018
)

A16_CAMERA_PATH="vendor/xiaomi/redwood-miuicamera"
A16_CAMERA_REVERTS=(
    640ea9909561cc7e816ec68fb0eaa571f2f508a9
)

A16_VENDOR_PATH="vendor/xiaomi/redwood"
A16_VENDOR_BRANCH="sixteen-qpr2"

# ─── Pre-configured branches ──────────────────────────────────────
# If the chosen device tree branch name contains one of these words
# (case-insensitive), ROM selection and configuration are skipped.
PRECONFIGURED_KEYWORDS=(lunaris rising ascp)

# ─── Paths ────────────────────────────────────────────────────────
DEVICE="device/xiaomi/redwood"
VENDOR="vendor/xiaomi/redwood"
ANDROID_PRODUCTS="$DEVICE/AndroidProducts.mk"
BOARD_CONFIG="$DEVICE/BoardConfig.mk"
LINEAGE_MK="$DEVICE/lineage_redwood.mk"
SYSTEM_PROP="$DEVICE/configs/props/system.prop"

# ─── CLI options ──────────────────────────────────────────────────
DRY_RUN=0
FORCE_NO_COLOR=0

usage() {
    cat <<EOF
BlueHeart Advance Clone Script v${SCRIPT_VERSION}
Interactive setup for Xiaomi redwood trees, Dolby, vendor branch & ROM config.

Usage:
  bash clone.sh [OPTIONS]

Options:
  -d, --dry-run    Preview all steps without cloning, reverting, or editing files
      --no-color   Disable ANSI colors and styling
  -h, --help       Show this help message and exit
EOF
}

parse_args() {
    while (( $# > 0 )); do
        case "$1" in
            -d|--dry-run)  DRY_RUN=1; shift ;;
            --no-color)    FORCE_NO_COLOR=1; shift ;;
            -h|--help)     usage; exit 0 ;;
            --)            shift; break ;;
            *)
                printf 'Unknown option: %s\n\n' "$1" >&2
                usage >&2
                exit 1
                ;;
        esac
    done
}

# ─── Terminal capability & color theme ────────────────────────────
IS_TTY=0
USE_COLOR=0
TRUECOLOR=0

C_ACCENT="" C_ACCENT2="" C_OK="" C_WARN="" C_ERR=""
C_BORDER="" C_TEXT="" C_MUTED="" C_SEL_BG="" C_PILL=""
BOLD="" DIM="" NC=""

UI_W=66
RULE=""
TAB=$'\t'

init_ui() {
    [[ -t 0 && -t 1 ]] && IS_TTY=1
    if [[ -t 1 && -z "${NO_COLOR:-}" && "$FORCE_NO_COLOR" -eq 0 ]]; then
        USE_COLOR=1
        if [[ "${COLORTERM:-}" == "truecolor" || "${COLORTERM:-}" == "24bit" || "${TERM:-}" == *direct* ]]; then
            TRUECOLOR=1
        fi
    fi

    if (( TRUECOLOR )); then
        # Tokyo-Night inspired truecolor palette
        C_ACCENT=$'\033[38;2;125;207;255m'    # sky cyan
        C_ACCENT2=$'\033[38;2;187;154;247m'   # soft violet
        C_OK=$'\033[38;2;158;206;106m'        # mint green
        C_WARN=$'\033[38;2;224;175;104m'      # warm amber
        C_ERR=$'\033[38;2;247;118;142m'       # coral red
        C_BORDER=$'\033[38;2;86;95;137m'      # muted slate
        C_TEXT=$'\033[38;2;192;202;245m'      # crisp off-white
        C_MUTED=$'\033[38;2;120;124;153m'     # dimmed slate
        C_SEL_BG=$'\033[48;2;41;46;66m'       # subtle navy row highlight
        C_PILL=$'\033[48;2;36;40;59m'         # badge background
        BOLD=$'\033[1m'
        DIM=$'\033[2m'
        NC=$'\033[0m'
    elif (( USE_COLOR )); then
        C_ACCENT=$'\033[36m'
        C_ACCENT2=$'\033[35m'
        C_OK=$'\033[32m'
        C_WARN=$'\033[33m'
        C_ERR=$'\033[31m'
        C_BORDER=$'\033[90m'
        C_TEXT=$'\033[37m'
        C_MUTED=$'\033[90m'
        C_SEL_BG=$'\033[44m'
        C_PILL=$'\033[100m'
        BOLD=$'\033[1m'
        DIM=$'\033[2m'
        NC=$'\033[0m'
    fi

    # Responsive card width clamped to [58, 76]
    local cols=80
    if (( IS_TTY )) && command -v tput >/dev/null 2>&1; then
        cols=$(tput cols 2>/dev/null || echo 80)
    fi
    [[ "$cols" =~ ^[0-9]+$ ]] || cols=80
    UI_W=$(( cols - 6 ))
    (( UI_W > 74 )) && UI_W=74
    (( UI_W < 54 )) && UI_W=54

    printf -v RULE '%*s' "$UI_W" ''
    RULE=${RULE// /─}
}

# ─── Cleanup & traps ──────────────────────────────────────────────
START_TIME=$SECONDS
WORK_TMP=""
SPIN_PID=""

cleanup() {
    local rc=$?
    if [[ -n "$SPIN_PID" ]] && kill -0 "$SPIN_PID" 2>/dev/null; then
        kill "$SPIN_PID" 2>/dev/null || true
        wait "$SPIN_PID" 2>/dev/null || true
    fi
    [[ -t 1 ]] && printf '\033[?25h'
    [[ -t 0 ]] && stty echo 2>/dev/null || true
    if [[ -n "$WORK_TMP" && -d "$WORK_TMP" ]]; then
        rm -rf -- "$WORK_TMP"
    fi
    return "$rc"
}
trap cleanup EXIT
trap 'printf "\n"; fail "Cancelled."; exit 130' INT TERM

check_deps() {
    local cmd
    local -a missing=()
    for cmd in git awk sed grep mktemp; do
        command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
    done
    if (( ${#missing[@]} > 0 )); then
        printf 'Missing required commands: %s\n' "${missing[*]}" >&2
        exit 1
    fi
}

# ─── Drawing primitives ───────────────────────────────────────────
repeat_ch() {
    local ch="$1" n="$2" out=""
    (( n <= 0 )) && return 0
    printf -v out '%*s' "$n" ''
    printf '%s' "${out// /$ch}"
}

fit_text() {
    local s="$1" max="$2"
    (( max <= 0 )) && return 0
    if (( ${#s} > max )); then
        if (( max > 1 )); then
            printf '%s…' "${s:0:$((max - 1))}"
        else
            printf '…'
        fi
    else
        printf '%s' "$s"
    fi
}

pad_text() {
    local s="$1" w="$2"
    s=$(fit_text "$s" "$w")
    local pad=$(( w - ${#s} ))
    printf '%s' "$s"
    (( pad > 0 )) && printf '%*s' "$pad" ''
}

info() { printf '  %s●%s %s\n' "$C_ACCENT" "$NC" "$*"; }
ok()   { printf '  %s✔%s %s\n' "$C_OK" "$NC" "$*"; }
warn() { printf '  %s▲%s %s\n' "$C_WARN" "$NC" "$*"; }
fail() { printf '  %s✘%s %s\n' "$C_ERR" "$NC" "$*" >&2; }

clear_screen() {
    (( IS_TTY )) && printf '\033[2J\033[H'
}

# card_top [title] [right_tag] [border_color]
card_top() {
    local title="${1:-}" tag="${2:-}" bc="${3:-$C_BORDER}"
    local inner=$(( UI_W ))
    if [[ -z "$title" ]]; then
        printf '  %s╭%s╮%s\n' "$bc" "$RULE" "$NC"
        return
    fi

    local t_vis=" $title "
    local r_vis=""
    [[ -n "$tag" ]] && r_vis=" $tag "
    local fill=$(( inner - 1 - ${#t_vis} - ${#r_vis} ))
    if (( fill < 1 )); then
        t_vis=$(fit_text "$t_vis" $(( inner - ${#r_vis} - 3 )))
        fill=$(( inner - 1 - ${#t_vis} - ${#r_vis} ))
        (( fill < 0 )) && fill=0
    fi
    printf '  %s╭─%s%s%s%s%s' "$bc" "$NC" "$BOLD$C_ACCENT" "$t_vis" "$NC$bc" "$(repeat_ch '─' "$fill")"
    if [[ -n "$r_vis" ]]; then
        printf '%s%s%s' "$C_MUTED" "$r_vis" "$bc"
    fi
    printf '╮%s\n' "$NC"
}

# card_bot [hint] [border_color]
card_bot() {
    local hint="${1:-}" bc="${2:-$C_BORDER}"
    if [[ -z "$hint" ]]; then
        printf '  %s╰%s╯%s\n' "$bc" "$RULE" "$NC"
        return
    fi
    local h_vis=" $hint "
    local fill=$(( UI_W - 1 - ${#h_vis} ))
    if (( fill < 1 )); then
        h_vis=$(fit_text "$h_vis" $(( UI_W - 2 )))
        fill=$(( UI_W - 1 - ${#h_vis} ))
        (( fill < 0 )) && fill=0
    fi
    printf '  %s╰%s%s%s%s─╯%s\n' "$bc" "$(repeat_ch '─' "$fill")" "$C_MUTED" "$h_vis" "$bc" "$NC"
}

# card_line TEXT [color] [style] [border_color]
card_line() {
    local text="$1" color="${2:-$C_TEXT}" style="${3:-}" bc="${4:-$C_BORDER}"
    local w=$(( UI_W - 4 ))
    printf '  %s│%s  %s%s%s%s  %s│%s\n' \
        "$bc" "$NC" "$style$color" "$(pad_text "$text" "$w")" "$NC" "" "$bc" "$NC"
}

# card_kv KEY VALUE [val_color] [border_color]
card_kv() {
    local k="$1" v="$2" vc="${3:-$C_TEXT}" bc="${4:-$C_BORDER}"
    local kw=11
    local vw=$(( UI_W - 4 - kw - 1 ))
    printf '  %s│%s  %s%-*s%s %s%s%s  %s│%s\n' \
        "$bc" "$NC" "$C_MUTED" "$kw" "$k" "$NC" "$vc" "$(pad_text "$v" "$vw")" "$NC" "$bc" "$NC"
}

# card_center TEXT [color] [style] [border_color]
card_center() {
    local text="$1" color="${2:-$C_TEXT}" style="${3:-}" bc="${4:-$C_BORDER}"
    local w=$(( UI_W - 2 ))
    text=$(fit_text "$text" "$w")
    local l=$(( (w - ${#text}) / 2 ))
    local r=$(( w - ${#text} - l ))
    printf '  %s│%s %*s%s%s%s%s%*s %s│%s\n' \
        "$bc" "$NC" "$l" '' "$style$color" "$text" "$NC" "" "$r" '' "$bc" "$NC"
}

section() {
    local title="$1" tag="${2:-}"
    printf '\n'
    local fill=$(( UI_W - 3 - ${#title} - ${#tag} ))
    (( fill < 2 )) && fill=2
    printf '  %s◆ %s%s%s%s %s%s%s' \
        "$C_ACCENT2" "$BOLD$C_TEXT" "$title" "$NC" \
        "$C_BORDER" "$(repeat_ch '─' "$fill")" "$NC"
    if [[ -n "$tag" ]]; then
        printf ' %s%s%s' "$C_MUTED" "$tag" "$NC"
    fi
    printf '\n'
}

progress_bar() {
    local cur="$1" total="$2" bar_w="${3:-28}"
    local pct=0 filled=0 empty=$bar_w
    if (( total > 0 )); then
        pct=$(( cur * 100 / total ))
        filled=$(( cur * bar_w / total ))
        empty=$(( bar_w - filled ))
    fi
    printf '%s%s%s%s%s  %s%3d%%%s' \
        "$C_ACCENT" "$(repeat_ch '━' "$filled")" \
        "$C_BORDER" "$(repeat_ch '░' "$empty")" "$NC" \
        "$BOLD$C_TEXT" "$pct" "$NC"
}

# ─── Banner & step rail ───────────────────────────────────────────
WIZARD_STEPS=(Keys Kernel Camera Dolby Device Vendor Review)

render_banner() {
    local mode_tag="v${SCRIPT_VERSION}"
    (( DRY_RUN )) && mode_tag="DRY RUN · v${SCRIPT_VERSION}"
    local cwd_disp
    cwd_disp=$(fit_text "$PWD" $(( UI_W - 22 )))

    printf '\n'
    card_top "BLUEHEART · REDWOOD SETUP" "$mode_tag" "$C_ACCENT"
    card_line "Xiaomi POCO X5 Pro 5G  ·  trees, Dolby & ROM config" "$C_TEXT" "$BOLD" "$C_ACCENT"
    card_line "Workspace: $cwd_disp" "$C_MUTED" "" "$C_ACCENT"
    card_bot "" "$C_ACCENT"
}

# render_rail ACTIVE_INDEX (0-based; pass -1 to hide)
render_rail() {
    local active="$1" i line=""
    local -a names=("${WIZARD_STEPS[@]}")
    printf '\n  '
    for i in "${!names[@]}"; do
        if (( i > 0 )); then
            if (( i <= active )); then
                printf '%s─%s' "$C_OK" "$NC"
            else
                printf '%s─%s' "$C_BORDER" "$NC"
            fi
        fi
        if (( i < active )); then
            printf '%s● %s%s' "$C_OK" "${names[i]}" "$NC"
        elif (( i == active )); then
            printf '%s◉ %s%s%s' "$C_ACCENT" "$BOLD" "${names[i]}" "$NC"
        else
            printf '%s○ %s%s' "$C_MUTED" "${names[i]}" "$NC"
        fi
        if (( i < ${#names[@]} - 1 )); then
            printf ' '
        fi
    done
    printf '\n'
}

render_summary_strip() {
    local -a parts=()
    [[ -n "$KEYS_NAME" ]]      && parts+=("Keys:$KEYS_NAME")
    [[ -n "$KERNEL_NAME" ]]    && parts+=("Kernel:$KERNEL_NAME")
    [[ -n "$CAMERA_NAME" ]]    && parts+=("Cam:$CAMERA_NAME")
    [[ -n "$DOLBY_NAME" ]]     && parts+=("Dolby:$DOLBY_NAME")
    [[ -n "$DEVICE_BRANCH" ]]  && parts+=("Dev:$DEVICE_BRANCH")
    [[ -n "$VENDOR_BRANCH" ]]  && parts+=("Ven:$VENDOR_BRANCH")
    (( ${#parts[@]} == 0 )) && return 0

    local joined="" p
    for p in "${parts[@]}"; do
        if [[ -z "$joined" ]]; then joined="$p"; else joined="$joined · $p"; fi
    done
    printf '  %s%s%s\n' "$C_MUTED" "$(fit_text "$joined" "$UI_W")" "$NC"
}

render_wizard_screen() {
    local step_idx="$1"
    if (( IS_TTY )); then
        clear_screen
        render_banner
        render_rail "$step_idx"
        (( step_idx > 0 )) && render_summary_strip
    fi
}

# ─── Spinner (for network lookups & reverts) ──────────────────────
SPIN_RC=0; SPIN_SECS=0; SPIN_OUT=""; SPIN_ERR=""
spin() {
    local msg="$1"; shift
    local frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏) i=0 start=$SECONDS
    SPIN_OUT="$WORK_TMP/spin.out"
    SPIN_ERR="$WORK_TMP/spin.err"
    : > "$SPIN_OUT"
    : > "$SPIN_ERR"

    "$@" >"$SPIN_OUT" 2>"$SPIN_ERR" </dev/null &
    SPIN_PID=$!

    if (( IS_TTY )); then
        printf '\033[?25l'
        while kill -0 "$SPIN_PID" 2>/dev/null; do
            printf '\r\033[K  %s%s%s %s %s(%ss)%s' \
                "$C_ACCENT" "${frames[i]}" "$NC" "$msg" "$C_MUTED" "$((SECONDS - start))" "$NC"
            i=$(( (i + 1) % ${#frames[@]} ))
            sleep 0.08
        done
        printf '\r\033[K\033[?25h'
    else
        printf '  ... %s\n' "$msg"
    fi

    wait "$SPIN_PID"
    SPIN_RC=$?
    SPIN_PID=""
    SPIN_SECS=$((SECONDS - start))
}

show_spin_error() {
    local l
    while IFS= read -r l; do
        printf '      %s%s%s\n' "$C_MUTED" "$l" "$NC" >&2
    done < <(tail -n 5 "$SPIN_ERR")
    if grep -qiE 'terminal prompts disabled|authentication failed|could not read username' "$SPIN_ERR"; then
        warn "This repo needs authentication — set up a credential helper (e.g. 'gh auth login') or use SSH."
    fi
}

# ─── Interactive Card Menu ────────────────────────────────────────
MENU_INDEX=0
MENU_VALUE=""
MENU_VISIBLE=9
ALLOW_BACK=0

# menu "Title" "label[<TAB>hint]" ...
# Sets MENU_INDEX (index into original args) and MENU_VALUE (label).
# Returns 0 on selection, 2 on back (when ALLOW_BACK=1).
menu() {
    local title="$1"; shift
    local -a labels=() hints=() filt_idx=()
    local item
    for item in "$@"; do
        labels+=("${item%%"$TAB"*}")
        if [[ "$item" == *"$TAB"* ]]; then hints+=("${item#*"$TAB"}"); else hints+=(""); fi
    done

    local n=${#labels[@]}
    if (( n == 0 )); then
        fail "Empty menu: $title"
        exit 1
    fi

    # Non-TTY plain numbered fallback
    if (( ! IS_TTY )); then
        local i ans
        printf '\n  ? %s\n' "$title"
        for i in "${!labels[@]}"; do
            if [[ -n "${hints[i]}" ]]; then
                printf '    %2d) %s  (%s)\n' $((i + 1)) "${labels[i]}" "${hints[i]}"
            else
                printf '    %2d) %s\n' $((i + 1)) "${labels[i]}"
            fi
        done
        while true; do
            IFS= read -r -p "  Choose [1-$n]: " ans || exit 1
            if [[ "$ans" == "b" || "$ans" == "B" ]] && (( ALLOW_BACK )); then
                return 2
            fi
            if [[ "$ans" =~ ^[0-9]+$ ]] && (( ans >= 1 && ans <= n )); then
                break
            fi
            warn "Invalid selection"
        done
        MENU_INDEX=$((ans - 1))
        MENU_VALUE="${labels[MENU_INDEX]}"
        return 0
    fi

    local sel=0 top=0 view=$MENU_VISIBLE first=1 drawn_lines=0
    local filtering=0 filter="" fl_lower lbl_lower hint_lower
    local inner=$(( UI_W - 4 ))
    local label_w=0
    for item in "${labels[@]}"; do
        (( ${#item} > label_w )) && label_w=${#item}
    done
    local max_label_w=$(( inner * 55 / 100 ))
    (( label_w > max_label_w )) && label_w=$max_label_w
    (( label_w < 12 )) && label_w=12

    local key rest read_rc i fcount idx row_text l_txt h_txt h_w count_tag footer

    printf '\n'
    printf '\033[?25l'

    while true; do
        # Compute filtered indices
        filt_idx=()
        if [[ -z "$filter" ]]; then
            for i in "${!labels[@]}"; do filt_idx+=("$i"); done
        else
            fl_lower=$(printf '%s' "$filter" | tr '[:upper:]' '[:lower:]')
            for i in "${!labels[@]}"; do
                lbl_lower=$(printf '%s' "${labels[i]}" | tr '[:upper:]' '[:lower:]')
                hint_lower=$(printf '%s' "${hints[i]}" | tr '[:upper:]' '[:lower:]')
                if [[ "$lbl_lower" == *"$fl_lower"* || "$hint_lower" == *"$fl_lower"* ]]; then
                    filt_idx+=("$i")
                fi
            done
        fi

        fcount=${#filt_idx[@]}
        if (( fcount == 0 )); then
            sel=0; top=0
        else
            (( sel >= fcount )) && sel=$((fcount - 1))
            (( sel < 0 )) && sel=0
            (( sel < top )) && top=$sel
            (( sel >= top + view )) && top=$((sel - view + 1))
            (( top < 0 )) && top=0
        fi

        local disp_rows=$fcount
        (( disp_rows > view )) && disp_rows=$view
        (( disp_rows == 0 )) && disp_rows=1

        # Move cursor up to redraw card in place
        if (( ! first )); then
            printf '\033[%dA\r\033[J' "$drawn_lines"
        fi
        first=0
        drawn_lines=0

        count_tag=""
        if (( n > view || filtering || ${#filter} > 0 )); then
            if (( fcount > 0 )); then
                count_tag="$((sel + 1))/${fcount}"
            else
                count_tag="0/${n}"
            fi
        fi

        card_top "$title" "$count_tag" "$C_BORDER"
        drawn_lines=$((drawn_lines + 1))

        if (( filtering )); then
            local fdisp="/ $filter"
            card_line "$(pad_text "$fdisp" "$inner")" "$C_ACCENT" "$BOLD" "$C_BORDER"
            drawn_lines=$((drawn_lines + 1))
        elif [[ -n "$filter" ]]; then
            local fdisp="Filter: $filter  (/ edit · esc clear)"
            card_line "$(pad_text "$fdisp" "$inner")" "$C_ACCENT2" "" "$C_BORDER"
            drawn_lines=$((drawn_lines + 1))
        fi

        if (( fcount == 0 )); then
            card_line "  No matches for '$filter'" "$C_WARN" "" "$C_BORDER"
            drawn_lines=$((drawn_lines + 1))
        else
            for (( i = 0; i < disp_rows; i++ )); do
                idx=${filt_idx[top + i]}
                l_txt=$(pad_text "${labels[idx]}" "$label_w")
                h_w=$(( inner - 2 - label_w - 2 ))
                h_txt=""
                if [[ -n "${hints[idx]}" && h_w -gt 2 ]]; then
                    h_txt=$(pad_text "${hints[idx]}" "$h_w")
                else
                    h_txt=$(repeat_ch ' ' "$(( h_w > 0 ? h_w : 0 ))")
                fi

                if (( top + i == sel )); then
                    printf '  %s│%s %s %s❯ %s%s  %s%s%s  %s│%s\n' \
                        "$C_BORDER" "$NC" \
                        "$C_SEL_BG" "$BOLD$C_ACCENT" "$l_txt" "$NC$C_SEL_BG" \
                        "$C_TEXT" "$h_txt" "$NC" \
                        "$C_BORDER" "$NC"
                else
                    printf '  %s│%s  %s  %s%s  %s%s%s  %s│%s\n' \
                        "$C_BORDER" "$NC" \
                        "$C_TEXT" "$l_txt" "$NC" \
                        "$C_MUTED" "$h_txt" "$NC" \
                        "$C_BORDER" "$NC"
                fi
                drawn_lines=$((drawn_lines + 1))
            done
        fi

        if (( filtering )); then
            footer="↑↓ move · ↵ pick · esc clear"
        else
            footer="↑↓ move"
            (( n > 5 )) && footer="$footer · / filter"
            (( ALLOW_BACK )) && footer="$footer · ← back"
            footer="$footer · ↵ select"
        fi
        card_bot "$footer" "$C_BORDER"
        drawn_lines=$((drawn_lines + 1))

        # Read single keypress (distinguish Enter rc=0 key="" from EOF rc!=0)
        key=""
        IFS= read -rsn1 key
        read_rc=$?
        if (( read_rc != 0 )); then
            printf '\033[?25h'
            exit 130
        fi
        if [[ "$key" == $'\033' ]]; then
            rest=""
            IFS= read -rsn2 -t 0.05 rest || true
            if [[ "$rest" == "[5" || "$rest" == "[6" ]]; then
                IFS= read -rsn1 -t 0.05 _ || true
            fi
            key+="$rest"
        fi

        if (( filtering )); then
            case "$key" in
                $'\033[A'|$'\033OA') (( fcount > 0 )) && sel=$(( (sel - 1 + fcount) % fcount )) ;;
                $'\033[B'|$'\033OB') (( fcount > 0 )) && sel=$(( (sel + 1) % fcount )) ;;
                $'\033')             filtering=0; filter=""; sel=0; top=0 ;;
                $'\177'|$'\010')     filter="${filter%?}"; sel=0; top=0 ;;
                '')
                    if (( fcount > 0 )); then
                        break
                    fi
                    ;;
                *)
                    if [[ "$key" =~ ^[[:print:]]$ ]]; then
                        filter+="$key"
                        sel=0; top=0
                    fi
                    ;;
            esac
            continue
        fi

        case "$key" in
            $'\033[A'|$'\033OA'|k) (( fcount > 0 )) && sel=$(( (sel - 1 + fcount) % fcount )) ;;
            $'\033[B'|$'\033OB'|j) (( fcount > 0 )) && sel=$(( (sel + 1) % fcount )) ;;
            g)                     sel=0; top=0 ;;
            G)                     (( fcount > 0 )) && sel=$((fcount - 1)) ;;
            /)                     filtering=1; sel=0; top=0 ;;
            $'\033[D'|$'\033OD'|b)
                if (( ALLOW_BACK )); then
                    printf '\033[%dA\r\033[J\033[?25h' "$drawn_lines"
                    return 2
                fi
                ;;
            $'\033')
                if [[ -n "$filter" ]]; then
                    filter=""; sel=0; top=0
                elif (( ALLOW_BACK )); then
                    printf '\033[%dA\r\033[J\033[?25h' "$drawn_lines"
                    return 2
                fi
                ;;
            [1-9])
                local num=$((key - 1))
                (( num < fcount )) && sel=$num
                ;;
            q)
                printf '\033[?25h\n'
                fail "Cancelled."
                exit 130
                ;;
            '')
                if (( fcount > 0 )); then
                    break
                fi
                ;;
        esac
    done

    MENU_INDEX=${filt_idx[sel]}
    MENU_VALUE="${labels[MENU_INDEX]}"

    # Collapse card cleanly into a confirmation line
    printf '\033[%dA\r\033[J\033[?25h' "$drawn_lines"
    printf '  %s✔%s %s%s%s %s›%s %s%s%s\n' \
        "$C_OK" "$NC" "$C_MUTED" "$title" "$NC" "$C_BORDER" "$NC" "$BOLD$C_TEXT" "$MENU_VALUE" "$NC"
    return 0
}

# ask "Prompt" [default]  → sets ASK_REPLY (non-empty required)
ASK_REPLY=""
ask() {
    local prompt="$1" default="${2:-}" reply
    while true; do
        printf '\n  %s?%s %s%s%s' "$C_ACCENT2" "$NC" "$BOLD$C_TEXT" "$prompt" "$NC"
        [[ -n "$default" ]] && printf ' %s(%s)%s' "$C_MUTED" "$default" "$NC"
        printf ' %s›%s ' "$C_ACCENT" "$NC"
        IFS= read -r reply || exit 130
        reply="${reply:-$default}"
        [[ -n "$reply" ]] && break
        warn "A value is required"
    done
    ASK_REPLY="$reply"
}

# ─── Branch helpers ───────────────────────────────────────────────
is_a16_branch() {
    local b lower kw
    b="$1"
    lower=$(printf '%s' "$b" | tr '[:upper:]' '[:lower:]')
    for kw in "${A16_MATCH_KEYWORDS[@]}"; do
        if [[ "$lower" == *"$kw"* ]]; then
            return 0
        fi
    done
    return 1
}

fetch_remote_branches() {
    # fetch_remote_branches REPO_URL OUT_ARRAY_NAME OUT_HEAD_VAR_NAME
    local url="$1" arr_name="$2" head_var="$3" label
    label=$(basename "$url" .git)

    spin "Fetching branches from $label" git ls-remote --heads "$url"
    if (( SPIN_RC != 0 )); then
        fail "Could not fetch branches from $label"
        show_spin_error
        exit 1
    fi

    local -a found=()
    mapfile -t found < <(awk '{sub(/^refs\/heads\//, "", $2); print $2}' "$SPIN_OUT" | sort)
    if (( ${#found[@]} == 0 )); then
        fail "No branches found in $url"
        exit 1
    fi

    local head_ref=""
    spin "Checking default branch for $label" git ls-remote --symref "$url" HEAD
    if (( SPIN_RC == 0 )); then
        head_ref=$(awk '$1 == "ref:" && $3 == "HEAD" {sub(/^refs\/heads\//, "", $2); print $2; exit}' "$SPIN_OUT")
    fi

    local -n _arr_ref="$arr_name"
    local -n _head_ref="$head_var"
    _arr_ref=("${found[@]}")
    _head_ref="$head_ref"
}

# ─── Wizard state & caches ────────────────────────────────────────
KEYS_NAME=""; KEYS_URL=""; KEYS_DEST=""
KERNEL_NAME=""; KERNEL_URL=""; KERNEL_DEST=""
CAMERA_NAME=""; CAMERA_URL=""; CAMERA_DEST=""
DOLBY_NAME=""; DOLBY_BRANCH=""; DOLBY_URL=""; DOLBY_DEST="hardware/dolby"

DEVICE_BRANCH=""
DEVICE_BRANCHES=()
DEVICE_HEAD=""

VENDOR_BRANCH=""
VENDOR_BRANCHES=()
VENDOR_HEAD=""
VENDOR_AUTO_MATCH=0
VENDOR_AUTO_REASON=""

PRECONFIGURED_MATCH=""
ROM=""; ROM_LABEL=""
PREFIX=""; FLAGS=""

CLONED=0; SKIPPED=0; REVERTED=0; REVERT_FAILED=0

# ─── Wizard steps (support back navigation) ───────────────────────
step_keys() {
    render_wizard_screen 0
    ALLOW_BACK=0
    menu "Signing keys" \
        "Default keys${TAB}BlueHeart01/keys  →  vendor/lineage-priv/keys" \
        "POS keys${TAB}BlueHeart01/POS-keys  →  vendor/lineage-priv" || return $?
    case $MENU_INDEX in
        0) KEYS_NAME="Default keys"; KEYS_URL="$KEYS_REPO";     KEYS_DEST="vendor/lineage-priv/keys" ;;
        1) KEYS_NAME="POS keys";     KEYS_URL="$POS_KEYS_REPO"; KEYS_DEST="vendor/lineage-priv" ;;
    esac
    return 0
}

step_kernel() {
    local -a items=()
    local e l u d
    for e in "${KERNEL_OPTIONS[@]}"; do
        IFS='|' read -r l u d <<< "$e"
        items+=("$l${TAB}→  $d")
    done
    render_wizard_screen 1
    ALLOW_BACK=1
    menu "Kernel" "${items[@]}" || return $?
    IFS='|' read -r KERNEL_NAME KERNEL_URL KERNEL_DEST <<< "${KERNEL_OPTIONS[MENU_INDEX]}"
    return 0
}

step_camera() {
    local -a items=()
    local e l u d
    for e in "${CAMERA_OPTIONS[@]}"; do
        IFS='|' read -r l u d <<< "$e"
        items+=("$l${TAB}→  $d")
    done
    render_wizard_screen 2
    ALLOW_BACK=1
    menu "MIUI camera" "${items[@]}" || return $?
    IFS='|' read -r CAMERA_NAME CAMERA_URL CAMERA_DEST <<< "${CAMERA_OPTIONS[MENU_INDEX]}"
    return 0
}

step_dolby() {
    local -a items=()
    local e l b u d hint
    for e in "${DOLBY_OPTIONS[@]}"; do
        IFS='|' read -r l b u d <<< "$e"
        if [[ -z "$b" ]]; then
            hint="don't clone $d"
        else
            hint="$b  →  $d"
        fi
        items+=("$l${TAB}$hint")
    done
    render_wizard_screen 3
    ALLOW_BACK=1
    menu "Dolby Atmos" "${items[@]}" || return $?
    IFS='|' read -r DOLBY_NAME DOLBY_BRANCH DOLBY_URL DOLBY_DEST <<< "${DOLBY_OPTIONS[MENU_INDEX]}"
    return 0
}

step_device_branch() {
    render_wizard_screen 4
    if (( ${#DEVICE_BRANCHES[@]} == 0 )); then
        fetch_remote_branches "$DEVICE_REPO" DEVICE_BRANCHES DEVICE_HEAD
    fi

    # Pin default HEAD first; label A16/pre-configured branches cleanly
    local -a ordered=() items=()
    local b tag
    if [[ -n "$DEVICE_HEAD" ]]; then
        ordered+=("$DEVICE_HEAD")
    fi
    for b in "${DEVICE_BRANCHES[@]}"; do
        [[ "$b" == "$DEVICE_HEAD" ]] && continue
        ordered+=("$b")
    done

    for b in "${ordered[@]}"; do
        tag=""
        [[ "$b" == "$DEVICE_HEAD" ]] && tag="default"
        if is_a16_branch "$b"; then
            if [[ -n "$tag" ]]; then tag="$tag · A16"; else tag="A16"; fi
        fi
        items+=("$b${TAB}$tag")
    done

    ALLOW_BACK=1
    menu "Device tree branch (redwood)" "${items[@]}" || return $?
    DEVICE_BRANCH="$MENU_VALUE"

    # Check pre-configured ROM keywords
    PRECONFIGURED_MATCH=""
    local lower kw
    lower=$(printf '%s' "$DEVICE_BRANCH" | tr '[:upper:]' '[:lower:]')
    for kw in "${PRECONFIGURED_KEYWORDS[@]}"; do
        if [[ "$lower" == *"$kw"* ]]; then
            PRECONFIGURED_MATCH="$kw"
            break
        fi
    done
    return 0
}

step_vendor_branch() {
    render_wizard_screen 5
    if (( ${#VENDOR_BRANCHES[@]} == 0 )); then
        fetch_remote_branches "$VENDOR_REPO" VENDOR_BRANCHES VENDOR_HEAD
    fi

    # Determine recommended vendor branch for the selected device branch
    local preferred="" hint_pref=""
    VENDOR_AUTO_MATCH=0
    VENDOR_AUTO_REASON=""

    if is_a16_branch "$DEVICE_BRANCH"; then
        local b
        for b in "${VENDOR_BRANCHES[@]}"; do
            if [[ "$b" == "$A16_VENDOR_BRANCH" ]]; then
                preferred="$b"
                break
            fi
        done
        if [[ -z "$preferred" ]]; then
            for b in "${VENDOR_BRANCHES[@]}"; do
                if is_a16_branch "$b"; then
                    preferred="$b"
                    break
                fi
            done
        fi
        if [[ -n "$preferred" ]]; then
            VENDOR_AUTO_MATCH=1
            VENDOR_AUTO_REASON="auto-matched for $DEVICE_BRANCH (A16)"
            hint_pref="recommended · $VENDOR_AUTO_REASON"
        fi
    else
        preferred="$VENDOR_HEAD"
        hint_pref="default"
    fi

    local -a ordered=() items=()
    local b tag
    if [[ -n "$preferred" ]]; then
        ordered+=("$preferred")
    fi
    for b in "${VENDOR_BRANCHES[@]}"; do
        [[ "$b" == "$preferred" ]] && continue
        ordered+=("$b")
    done

    for b in "${ordered[@]}"; do
        tag=""
        if [[ "$b" == "$preferred" ]]; then
            tag="$hint_pref"
        elif [[ "$b" == "$VENDOR_HEAD" ]]; then
            tag="default (A17)"
        elif is_a16_branch "$b"; then
            tag="A16"
        fi
        items+=("$b${TAB}$tag")
    done

    if (( VENDOR_AUTO_MATCH )); then
        info "Detected A16 device branch ${BOLD}$DEVICE_BRANCH${NC} — pre-selecting vendor ${BOLD}$preferred${NC}"
    fi

    ALLOW_BACK=1
    menu "Vendor tree branch (redwood)" "${items[@]}" || return $?
    VENDOR_BRANCH="$MENU_VALUE"
    if [[ "$VENDOR_BRANCH" != "$preferred" ]]; then
        VENDOR_AUTO_MATCH=0
        VENDOR_AUTO_REASON=""
    fi
    return 0
}

step_review() {
    render_wizard_screen 6
    printf '\n'
    local tag="ready"
    (( DRY_RUN )) && tag="dry-run"
    card_top "Review configuration" "$tag" "$C_ACCENT"
    card_kv "Keys"    "$KEYS_NAME  →  $KEYS_DEST"
    card_kv "Kernel"  "$KERNEL_NAME  →  $KERNEL_DEST"
    card_kv "Camera"  "$CAMERA_NAME  →  $CAMERA_DEST"
    if [[ -n "$DOLBY_BRANCH" ]]; then
        card_kv "Dolby" "$DOLBY_NAME ($DOLBY_BRANCH)  →  $DOLBY_DEST" "$C_ACCENT"
    else
        card_kv "Dolby" "Skipped (hardware/dolby untouched)" "$C_MUTED"
    fi
    card_kv "Device"  "$DEVICE_BRANCH  →  $DEVICE" "$C_TEXT"
    if (( VENDOR_AUTO_MATCH )); then
        card_kv "Vendor" "$VENDOR_BRANCH (auto-matched A16)  →  $VENDOR" "$C_OK"
    else
        card_kv "Vendor" "$VENDOR_BRANCH  →  $VENDOR" "$C_TEXT"
    fi
    card_kv "Extras"  "hardware/xiaomi, BCR, ViPER4AndroidFX" "$C_MUTED"
    if [[ -n "$PRECONFIGURED_MATCH" ]]; then
        card_kv "ROM" "pre-configured ($PRECONFIGURED_MATCH) — selection skipped" "$C_WARN"
    else
        card_kv "ROM" "choose after cloning" "$C_TEXT"
    fi
    card_bot "" "$C_ACCENT"

    local go_label="Start cloning"
    (( DRY_RUN )) && go_label="Preview cloning (dry-run)"
    ALLOW_BACK=1
    menu "Proceed?" \
        "$go_label${TAB}clone all selected repositories" \
        "Go back${TAB}adjust selections" \
        "Cancel${TAB}exit without changing anything" || return $?
    case $MENU_INDEX in
        0) return 0 ;;
        1) return 2 ;;
        *) info "Nothing was cloned. Bye!"; exit 0 ;;
    esac
}

run_wizard() {
    local step=0 rc=0
    while (( step <= 6 )); do
        rc=0
        case $step in
            0) step_keys          || rc=$? ;;
            1) step_kernel        || rc=$? ;;
            2) step_camera        || rc=$? ;;
            3) step_dolby         || rc=$? ;;
            4) step_device_branch || rc=$? ;;
            5) step_vendor_branch || rc=$? ;;
            6) step_review        || rc=$? ;;
        esac
        if (( rc == 2 )); then
            (( step > 0 )) && step=$((step - 1))
        elif (( rc == 0 )); then
            step=$((step + 1))
        else
            exit "$rc"
        fi
    done
}

# ─── Clone Dashboard ──────────────────────────────────────────────
Q_NAME=() Q_URL=() Q_DEST=() Q_BRANCH=() Q_STATE=() Q_NOTE=()
DASH_LINES=0

build_clone_queue() {
    local entry url dest
    Q_NAME=() Q_URL=() Q_DEST=() Q_BRANCH=() Q_STATE=() Q_NOTE=()

    add_q() {
        Q_NAME+=("$(basename "$1" .git)")
        Q_URL+=("$1")
        Q_DEST+=("$2")
        Q_BRANCH+=("${3:-}")
        Q_STATE+=("pending")
        Q_NOTE+=("${3:-default}")
    }

    add_q "$KEYS_URL"    "$KEYS_DEST"   ""
    add_q "$DEVICE_REPO" "$DEVICE"      "$DEVICE_BRANCH"
    add_q "$VENDOR_REPO" "$VENDOR"      "$VENDOR_BRANCH"
    add_q "$KERNEL_URL"  "$KERNEL_DEST" ""
    add_q "$CAMERA_URL"  "$CAMERA_DEST" ""
    if [[ -n "$DOLBY_BRANCH" && -n "$DOLBY_URL" ]]; then
        add_q "$DOLBY_URL" "$DOLBY_DEST" "$DOLBY_BRANCH"
    fi
    for entry in "${EXTRA_REPOS[@]}"; do
        url="${entry%%|*}"
        dest="${entry#*|}"
        add_q "$url" "$dest" ""
    done
}

render_dashboard() {
    local active_frame="${1:-⠋}"
    local total=${#Q_NAME[@]} done_cnt=0 i
    local inner=$(( UI_W - 4 ))

    for i in "${!Q_STATE[@]}"; do
        case "${Q_STATE[i]}" in
            done|skipped|dryrun) done_cnt=$((done_cnt + 1)) ;;
        esac
    done

    if (( IS_TTY && DASH_LINES > 0 )); then
        printf '\033[%dA\r\033[J' "$DASH_LINES"
    fi
    DASH_LINES=0

    local bar_w=$(( inner - 22 ))
    (( bar_w > 34 )) && bar_w=34
    (( bar_w < 12 )) && bar_w=12

    card_top "Cloning repositories" "$done_cnt/$total" "$C_ACCENT"
    DASH_LINES=$((DASH_LINES + 1))

    # Progress line
    local pct=0 filled=0 empty=$bar_w
    if (( total > 0 )); then
        pct=$(( done_cnt * 100 / total ))
        filled=$(( done_cnt * bar_w / total ))
        empty=$(( bar_w - filled ))
    fi
    local prog_label="Progress  "
    local right_pad=$(( inner - ${#prog_label} - bar_w - 6 ))
    (( right_pad < 0 )) && right_pad=0
    printf '  %s│%s  %s%s%s%s%s%s%s%s  %s%3d%%%s%*s  %s│%s\n' \
        "$C_BORDER" "$NC" \
        "$C_MUTED" "$prog_label" "$NC" \
        "$C_ACCENT" "$(repeat_ch '━' "$filled")" \
        "$C_BORDER" "$(repeat_ch '░' "$empty")" "$NC" \
        "$BOLD$C_TEXT" "$pct" "$NC" "$right_pad" '' \
        "$C_BORDER" "$NC"
    DASH_LINES=$((DASH_LINES + 1))

    card_line "$(repeat_ch '─' "$inner")" "$C_BORDER" "" "$C_BORDER"
    DASH_LINES=$((DASH_LINES + 1))

    local nw=25
    (( inner >= 66 )) && nw=27
    local dw=$(( inner - nw - 13 )) sym scol ncol
    (( dw < 12 )) && dw=12
    for i in "${!Q_NAME[@]}"; do
        case "${Q_STATE[i]}" in
            done)    sym="✔"; scol="$C_OK";     ncol="$C_OK" ;;
            skipped) sym="⊘"; scol="$C_WARN";   ncol="$C_WARN" ;;
            dryrun)  sym="◌"; scol="$C_ACCENT"; ncol="$C_ACCENT" ;;
            active)  sym="$active_frame"; scol="$C_ACCENT"; ncol="$C_ACCENT" ;;
            failed)  sym="✘"; scol="$C_ERR";    ncol="$C_ERR" ;;
            *)       sym="○"; scol="$C_MUTED";  ncol="$C_MUTED" ;;
        esac
        printf '  %s│%s  %s%s%s %s%s%s %s%s%s %s%s%s  %s│%s\n' \
            "$C_BORDER" "$NC" \
            "$scol" "$sym" "$NC" \
            "$C_TEXT" "$(pad_text "${Q_NAME[i]}" "$nw")" "$NC" \
            "$C_MUTED" "$(pad_text "${Q_DEST[i]}" "$dw")" "$NC" \
            "$ncol" "$(printf '%9s' "$(fit_text "${Q_NOTE[i]}" 9)")" "$NC" \
            "$C_BORDER" "$NC"
        DASH_LINES=$((DASH_LINES + 1))
    done

    card_bot "" "$C_BORDER"
    DASH_LINES=$((DASH_LINES + 1))
}

step_clone() {
    build_clone_queue
    DASH_LINES=0
    local i url dest branch name frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏) fi=0 start

    if (( IS_TTY )); then
        clear_screen
        render_banner
    fi
    section "Cloning" "${#Q_NAME[@]} repositories"

    for i in "${!Q_NAME[@]}"; do
        url="${Q_URL[i]}"
        dest="${Q_DEST[i]}"
        branch="${Q_BRANCH[i]}"
        name="${Q_NAME[i]}"

        if (( DRY_RUN )); then
            Q_STATE[i]="dryrun"
            Q_NOTE[i]="dry-run"
            CLONED=$((CLONED + 1))
            if (( IS_TTY )); then
                render_dashboard
                sleep 0.04
            else
                info "[dry-run] git clone ${branch:+-b $branch }$url $dest"
            fi
            continue
        fi

        # Existing non-empty directory prompt
        if [[ -d "$dest" && -n "$(ls -A "$dest" 2>/dev/null)" ]]; then
            if (( IS_TTY )); then
                render_dashboard
                DASH_LINES=0   # keep dashboard visible above prompt
            fi
            warn "${BOLD}$dest${NC} already exists and is not empty"
            ALLOW_BACK=0
            menu "What should I do with $dest?" \
                "Skip${TAB}keep what's already there" \
                "Re-clone${TAB}delete $dest and clone again" \
                "Abort${TAB}stop the script"
            case $MENU_INDEX in
                0)
                    Q_STATE[i]="skipped"
                    Q_NOTE[i]="skipped"
                    SKIPPED=$((SKIPPED + 1))
                    continue
                    ;;
                1)
                    rm -rf -- "$dest" || { fail "Failed to remove $dest"; exit 1; }
                    ;;
                *)
                    fail "Aborted."
                    exit 1
                    ;;
            esac
        fi

        mkdir -p "$(dirname "$dest")" || { fail "Failed to create parent dir for $dest"; exit 1; }
        local -a git_args=(clone)
        [[ -n "$branch" ]] && git_args+=(-b "$branch")

        Q_STATE[i]="active"
        Q_NOTE[i]="0s"
        SPIN_OUT="$WORK_TMP/clone.out"
        SPIN_ERR="$WORK_TMP/clone.err"
        : > "$SPIN_OUT"; : > "$SPIN_ERR"
        start=$SECONDS

        git "${git_args[@]}" "$url" "$dest" >"$SPIN_OUT" 2>"$SPIN_ERR" </dev/null &
        SPIN_PID=$!

        if (( IS_TTY )); then
            printf '\033[?25l'
            while kill -0 "$SPIN_PID" 2>/dev/null; do
                Q_NOTE[i]="$((SECONDS - start))s"
                render_dashboard "${frames[fi]}"
                fi=$(( (fi + 1) % ${#frames[@]} ))
                sleep 0.1
            done
            printf '\033[?25h'
        else
            printf '  ... Cloning %s → %s\n' "$name" "$dest"
        fi

        wait "$SPIN_PID"
        SPIN_RC=$?
        SPIN_PID=""
        local elapsed=$((SECONDS - start))

        if (( SPIN_RC != 0 )); then
            Q_STATE[i]="failed"
            Q_NOTE[i]="failed"
            (( IS_TTY )) && render_dashboard
            fail "Failed to clone ${BOLD}$name${NC} (${dest})"
            show_spin_error
            exit 1
        fi

        Q_STATE[i]="done"
        Q_NOTE[i]="${elapsed}s"
        CLONED=$((CLONED + 1))
        if (( ! IS_TTY )); then
            ok "$name → $dest (${elapsed}s)"
        fi
    done

    (( IS_TTY )) && render_dashboard
    printf '\n'
    if (( DRY_RUN )); then
        ok "Dry-run previewed $CLONED repositories (nothing was written)"
    elif (( SKIPPED > 0 )); then
        ok "Cloned $CLONED repositories, skipped $SKIPPED"
    else
        ok "All $CLONED repositories cloned"
    fi
}

# ─── Android 16 rollback ──────────────────────────────────────────
revert_commits() {
    local dest="$1"; shift
    local sha full short subject line
    local -a wanted=() ordered=() gitid=()

    info "${BOLD}$dest${NC}"
    if (( DRY_RUN )); then
        info "  [dry-run] would check & revert $# commit(s)"
        return 0
    fi
    if ! git -C "$dest" rev-parse --git-dir >/dev/null 2>&1; then
        warn "  not a git repository — skipped"
        return 0
    fi

    if [[ -z "$(git config user.name 2>/dev/null || true)" || -z "$(git config user.email 2>/dev/null || true)" ]]; then
        gitid=(-c user.name="clone.sh" -c user.email="clone@localhost")
    fi

    for sha in "$@"; do
        short="${sha:0:9}"
        if ! full=$(git -C "$dest" rev-parse --verify --quiet "$sha^{commit}"); then
            warn "  $short not found — skipped"
            continue
        fi
        if ! git -C "$dest" merge-base --is-ancestor "$full" HEAD; then
            warn "  $short is not in this branch's history — skipped"
            continue
        fi
        wanted+=("$full")
    done
    (( ${#wanted[@]} > 0 )) || return 0

    mapfile -t ordered < <(git -C "$dest" rev-list HEAD | grep -Fx -f <(printf '%s\n' "${wanted[@]}"))

    for full in "${ordered[@]}"; do
        short="${full:0:9}"
        if [[ -n "$(git -C "$dest" log -n1 --format=%H --grep="This reverts commit $full" HEAD)" ]]; then
            ok "  $short already reverted"
            continue
        fi

        subject=$(git -C "$dest" log -n1 --format=%s "$full")
        spin "Reverting $short in $dest" git "${gitid[@]}" -C "$dest" revert --no-edit "$full"
        if (( SPIN_RC != 0 )); then
            fail "  Could not revert ${BOLD}$short${NC} ${C_MUTED}(${subject:0:50})${NC}"
            while IFS= read -r line; do
                printf '        %s%s%s\n' "$C_MUTED" "$line" "$NC" >&2
            done < <(grep -hE 'CONFLICT|error:' "$SPIN_OUT" "$SPIN_ERR" | head -n 4)
            git -C "$dest" revert --abort >/dev/null 2>&1 || true
            REVERT_FAILED=$((REVERT_FAILED + 1))
            warn "  Stopped $dest here — later commits may depend on this one"
            return 0
        fi
        REVERTED=$((REVERTED + 1))
        ok "  Reverted $short ${C_MUTED}(${subject:0:50})${NC}"
    done
}

step_a16() {
    local vendor_is_a16=0
    is_a16_branch "$VENDOR_BRANCH" && vendor_is_a16=1

    section "Android version"
    card_top "Android 16 rollback" "" "$C_BORDER"
    card_kv "Device" "$A16_DEVICE_PATH  ·  revert ${#A16_DEVICE_REVERTS[@]} commits"
    card_kv "Camera" "$A16_CAMERA_PATH  ·  revert ${#A16_CAMERA_REVERTS[@]} commit"
    if (( vendor_is_a16 )); then
        card_kv "Vendor" "$VENDOR_BRANCH (already A16 — no re-clone needed)" "$C_OK"
    else
        card_kv "Vendor" "$A16_VENDOR_PATH  ·  re-clone @ $A16_VENDOR_BRANCH" "$C_WARN"
    fi
    card_bot "" "$C_BORDER"

    ALLOW_BACK=0
    menu "Make tree A16?" \
        "Yes${TAB}apply the A16 changes above" \
        "Skip${TAB}keep the trees as cloned"
    if (( MENU_INDEX != 0 )); then
        info "Skipped — trees stay as cloned"
        return 0
    fi

    if (( ! vendor_is_a16 && ! DRY_RUN )); then
        spin "Checking branch $A16_VENDOR_BRANCH" git ls-remote --exit-code --heads "$VENDOR_REPO" "$A16_VENDOR_BRANCH"
        if (( SPIN_RC != 0 )); then
            fail "Branch '$A16_VENDOR_BRANCH' not found on $(basename "$VENDOR_REPO") — nothing was changed"
            show_spin_error
            return 0
        fi
    fi

    printf '\n'
    revert_commits "$A16_DEVICE_PATH" "${A16_DEVICE_REVERTS[@]}"
    revert_commits "$A16_CAMERA_PATH" "${A16_CAMERA_REVERTS[@]}"

    if (( vendor_is_a16 )); then
        ok "Vendor already on ${BOLD}$VENDOR_BRANCH${NC} (Android 16) — skipped re-clone"
    elif (( DRY_RUN )); then
        info "[dry-run] would replace $A16_VENDOR_PATH with branch $A16_VENDOR_BRANCH"
    else
        info "${BOLD}$A16_VENDOR_PATH${NC}"
        [[ -n "$A16_VENDOR_PATH" ]] && rm -rf -- "$A16_VENDOR_PATH"
        spin "Re-cloning vendor @ $A16_VENDOR_BRANCH" git clone -b "$A16_VENDOR_BRANCH" "$VENDOR_REPO" "$A16_VENDOR_PATH"
        if (( SPIN_RC != 0 )); then
            fail "Failed to re-clone $A16_VENDOR_PATH"
            show_spin_error
            exit 1
        fi
        VENDOR_BRANCH="$A16_VENDOR_BRANCH"
        ok "Vendor re-cloned @ ${BOLD}$A16_VENDOR_BRANCH${NC} (${SPIN_SECS}s)"
    fi

    printf '\n'
    if (( DRY_RUN )); then
        ok "Dry-run A16 preview complete"
    elif (( REVERT_FAILED > 0 )); then
        warn "Reverted $REVERTED commits, $REVERT_FAILED failed — fix those repos manually"
    else
        ok "Tree is now A16 ${C_MUTED}($REVERTED commits reverted, vendor on $VENDOR_BRANCH)${NC}"
    fi
}

# ─── ROM presets & configuration ──────────────────────────────────
rom_preset() {
case "$ROM" in

infinity)
PREFIX="infinity"
FLAGS='
INFINITY_BUILD_TYPE := OFFICIAL
TARGET_BOOT_ANIMATION_RES := 1080
TARGET_SUPPORTS_BLUR := true
INFINITY_MAINTAINER := BlueHeart016|Sᴀʏᴀɴシ
WITH_GAPPS := true
'
;;

avium)
PREFIX="avium"
FLAGS='
WITH_GMS := true
TARGET_GMS_TYPE := FULL
TARGET_FORCE_ENABLE_BLUR := true
AVIUM_FORCE_SET_FAKE_PROP := true
AVIUM_SETTINGS_SOC_MODEL_NAME := Snapdragon778G
AVIUM_SETTINGS_DEVICE_CODENAME := Redwood
AVIUM_MAINTAINER := BlueHeart016|Sᴀʏᴀɴシ
AVIUM_VERSION_APPEND_TIME_OF_DAY := true
'
;;

clover)
PREFIX="clover"
FLAGS='
WITH_GMS := true
TARGET_ENABLE_BLUR := true
TARGET_INCLUDE_PIXEL_LAUNCHER := true
CLOVER_MAINTAINER := BlueHeart016|Sᴀʏᴀɴシ
'
;;

axion)
PREFIX="lineage"
FLAGS='
WITH_GMS := true
WITH_GAPPS := true
TARGET_ENABLE_BLUR := true
TARGET_INCLUDES_LOS_PREBUILTS := true

# Camera information
AXION_CAMERA_REAR_INFO := 12,8,2
AXION_CAMERA_FRONT_INFO := 16

# Maintainer & Device info
AXION_MAINTAINER := Sᴀʏᴀɴシ
AXION_PROCESSOR := Snapdragon_778G
TORCH_STR_SUPPORTED := true
'
;;

pixelos)
PREFIX="custom"
FLAGS=''
;;

euclid)
PREFIX="euclid"
FLAGS='
WITH_GMS_COMMS_SUITE := true
TARGET_INCLUDE_STOCK_ARCORE := true
TARGET_INCLUDE_PIXEL_LAUNCHER := true
TARGET_PREBUILT_LAWNICONS := true
TARGET_BUILD_BCR := true
TARGET_BUILD_DOTGALLERY := true
EUCLID_MAINTAINER := BlueHeart016|Sᴀʏᴀɴシ
EUCLID_DEVICE := POCO_X5_PRO_5G
EUCLID_PROCESSOR := Snapdragon_778G_5G
'
;;

derpfest)
PREFIX="lineage"
FLAGS='
DERPFEST_MAINTAINER := BlueHeart016|Sᴀʏᴀɴシ
'
;;

ascp)
PREFIX="custom"
FLAGS='
# ASCP flags
WITH_GMS := true
ASCP_MAINTAINER := BlueHeart016|Sᴀʏᴀɴシ
WITH_BCR := true
WITH_REVANCED := true
ASCP_OFFICIAL := true

# Device props
TARGET_SUPPORTS_QUICK_TAP := true
TARGET_FACE_UNLOCK_SUPPORTED := true
TARGET_DISABLE_EPPE := true
TARGET_SUPPORTS_NEXT_GEN_ASSISTANT := true
TARGET_SUPPORTS_OMX_SERVICE := false
'
;;

esac
}

collect_custom_flags() {
    info "Enter custom flags, one per line (e.g. WITH_GMS := true)"
    printf '  %sPress Enter on an empty line when done.%s\n' "$C_MUTED" "$NC"
    FLAGS=""
    local line
    while IFS= read -r -p "    + " line; do
        [[ -z "$line" ]] && break
        FLAGS="$FLAGS
$line"
    done
}

step_rom() {
    local -a labels=(
        "Infinity" "Avium" "Clover" "Axion" "PixelOS" "EuclidOS" "Derpfest" "ASCP"
        "Other${TAB}unlisted ROM, enter prefix & flags"
        "Custom${TAB}edit the product mk file yourself"
    )
    local -a ids=(infinity avium clover axion pixelos euclid derpfest ascp other custom_manual)

    section "ROM selection"
    ALLOW_BACK=0
    menu "ROM to configure" "${labels[@]}"
    ROM="${ids[MENU_INDEX]}"
    ROM_LABEL="${labels[MENU_INDEX]%%"$TAB"*}"

    case "$ROM" in
        other)
            ask "ROM name (e.g. spark, rising, voltage)"
            ROM=$(printf '%s' "$ASK_REPLY" | tr '[:upper:]' '[:lower:]')
            ROM=${ROM//[[:space:]]/}
            ROM_LABEL="$ROM"
            warn "'$ROM' is not in the preset list"
            ask "Product prefix for this ROM" "$ROM"
            PREFIX=$(printf '%s' "$ASK_REPLY" | tr '[:upper:]' '[:lower:]')
            PREFIX=${PREFIX//[[:space:]]/}
            collect_custom_flags
            ;;
        custom_manual)
            ROM_LABEL="Custom (manual edit)"
            ;;
        *)
            rom_preset
            ;;
    esac
}

manual_edit() {
    local target editor="${EDITOR:-nano}"
    section "Manual mode"
    ask "Product mk filename (e.g. lineage_redwood.mk / spark_redwood.mk)"
    target="$DEVICE/$ASK_REPLY"

    if (( DRY_RUN )); then
        info "[dry-run] would open/create $target in $editor"
        return 0
    fi

    ALLOW_BACK=0
    if [[ -f "$target" ]]; then
        ok "Found $target"
        menu "What next?" "Open in $editor" "Exit and edit manually"
        case $MENU_INDEX in
            0) "$editor" "$target"; ok "File edited" ;;
            *) info "File location: $target"; exit 0 ;;
        esac
    else
        warn "$target not found"
        menu "What next?" "Create and open in $editor" "Exit and create manually"
        case $MENU_INDEX in
            0) touch "$target"; "$editor" "$target"; ok "File created and edited" ;;
            *) info "Expected location: $target"; exit 0 ;;
        esac
    fi
}

apply_rom() {
    local f new_file
    section "ROM configuration"
    info "Applying changes for ${BOLD}$ROM${NC}"

    if (( DRY_RUN )); then
        info "[dry-run] prefix: ${PREFIX:-lineage}  ·  target: ${DEVICE}/${PREFIX:-lineage}_redwood.mk"
        [[ -n "$FLAGS" ]] && info "[dry-run] would append ROM flags"
        [[ "$ROM" == "axion" ]] && info "[dry-run] would append Axion scroll optimizer props to $SYSTEM_PROP"
        [[ "$ROM" == "infinity" ]] && info "[dry-run] would insert Infinity system props into $SYSTEM_PROP"
        return 0
    fi

    for f in "$ANDROID_PRODUCTS" "$BOARD_CONFIG" "$LINEAGE_MK"; do
        if [[ ! -f "$f" ]]; then
            fail "Missing file: $f"
            exit 1
        fi
    done

    if [[ "$ROM" == "axion" || "$ROM" == "derpfest" ]]; then
        warn "This ROM uses a Lineage base — keeping the lineage prefix"
    else
        sed -i "/device\/lineage\/sepolicy/!s/lineage/$PREFIX/g" "$ANDROID_PRODUCTS" "$BOARD_CONFIG" "$LINEAGE_MK"
        new_file="$DEVICE/${PREFIX}_redwood.mk"
        if [[ "$LINEAGE_MK" != "$new_file" ]]; then
            mv -- "$LINEAGE_MK" "$new_file"
            LINEAGE_MK="$new_file"
        fi
        ok "Product makefile is now ${BOLD}${PREFIX}_redwood.mk${NC}"
    fi

    if [[ -n "$FLAGS" ]]; then
        printf '%s\n' "$FLAGS" >> "$LINEAGE_MK"
        ok "Flags appended to $LINEAGE_MK"
    fi

    if [[ "$ROM" == "axion" ]]; then
        if [[ -f "$SYSTEM_PROP" ]]; then
            cat >> "$SYSTEM_PROP" << 'EOF'

# Axion - Scroll Optimizer
persist.sys.perf.scroll_opt=true
persist.sys.perf.scroll_opt.heavy_app=2
EOF
            ok "Axion system props added"
        else
            warn "Missing $SYSTEM_PROP — Axion props NOT added"
        fi
    fi

    if [[ "$ROM" == "infinity" ]]; then
        if [[ -f "$SYSTEM_PROP" ]] && grep -q 'persist.vendor.cne.feature=1' "$SYSTEM_PROP"; then
            sed -i '/persist.vendor.cne.feature=1/a\
\
# Infinity\
ro.product.marketname=Poco X5 Pro 5G\
ro.infinity.soc=Snapdragon 778G 5G\
ro.infinity.battery=5000 mAh\
ro.infinity.display=1080 x 2400, 120 Hz\
ro.infinity.camera=108MP + 8MP + 2MP' "$SYSTEM_PROP"
            ok "Infinity system props added"
        else
            warn "Anchor line 'persist.vendor.cne.feature=1' not found in $SYSTEM_PROP — Infinity props NOT added"
        fi
    fi
}

# ─── Finish ───────────────────────────────────────────────────────
finish() {
    local elapsed=$((SECONDS - START_TIME))
    local title="All done!" status="ROM configuration completed" bc="$C_OK"
    if (( DRY_RUN )); then
        title="Dry run complete!"
        status="No files or repos were modified"
        bc="$C_ACCENT"
    elif [[ -n "$PRECONFIGURED_MATCH" ]]; then
        status="Pre-configured branch ($PRECONFIGURED_MATCH) - no ROM changes needed"
    fi

    printf '\n'
    card_top "" "" "$bc"
    card_center "$title" "$bc" "$BOLD" "$bc"
    card_center "$status" "$C_TEXT" "" "$bc"
    card_center "Device: $DEVICE_BRANCH  ·  Vendor: $VENDOR_BRANCH" "$C_MUTED" "" "$bc"
    if [[ -n "$DOLBY_BRANCH" ]]; then
        card_center "Dolby: $DOLBY_NAME ($DOLBY_BRANCH)" "$C_MUTED" "" "$bc"
    fi
    card_center "Finished in $((elapsed / 60))m $((elapsed % 60))s" "$C_MUTED" "" "$bc"
    card_bot "" "$bc"
    printf '\n'
}

main() {
    parse_args "$@"
    check_deps
    init_ui
    WORK_TMP=$(mktemp -d) || { fail "Failed to create temporary directory"; exit 1; }

    if (( ! IS_TTY )); then
        render_banner
    fi

    run_wizard
    step_clone
    step_a16

    if [[ -n "$PRECONFIGURED_MATCH" ]]; then
        section "ROM selection"
        info "Branch ${BOLD}$DEVICE_BRANCH${NC} is already configured — skipping ROM selection"
    else
        step_rom
        if [[ "$ROM" == "custom_manual" ]]; then
            manual_edit
        else
            apply_rom
        fi
    fi

    finish
}

main "$@"
