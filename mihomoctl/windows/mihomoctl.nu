# mihomo.nu —— Mihomo 代理组/节点管理

export const MIHOMO_API = "http://127.0.0.1:9090"
export const MIHOMO_GROUP = "🔰 节点选择"

# ---- 内部辅助 ----

def get-auth [] {
    if ($env.MIHOMO_SECRET? | is-empty) {
        error make {msg: "Error: MIHOMO_SECRET is not set."}
    }
    {Authorization: $"Bearer ($env.MIHOMO_SECRET)"}
}

def fetch-proxies [] {
    http get $"($MIHOMO_API)/proxies" -H (get-auth) | get proxies
}

# ---- 命令 ----

# 显示所有 Selector / URLTest 类型的组及当前选中项
export def groups [] {
    fetch-proxies
    | transpose name info
    | where {|row| $row.info.type in ["Selector", "URLTest"]}
    | each {|row|
        let now = $row.info.now? | default "-"
        $"($row.name)  [($row.info.type)]  →  ($now)"
    }
}

# 列出组内所有节点；带 -d 时额外显示每个节点的延迟
export def nodes [
    --delay (-d)  # 显示每个节点的延迟
] {
    let proxies = fetch-proxies
    let g = $proxies | get $MIHOMO_GROUP

    # 需要延迟时，向 Mihomo 的 /group/:name/delay 端点请求
    let delays = if $delay {
        let encoded = $MIHOMO_GROUP | url encode
        let target = "https://www.gstatic.com/generate_204" | url encode
        let query = $"url=($target)&timeout=5000"
        try {
            http get $"($MIHOMO_API)/group/($encoded)/delay?($query)" -H (get-auth)
        } catch {
            {} # 延迟接口失败时不中断，只是都显示"失败/超时"
        }
    } else {
        {}
    }

    $g.all | each {|name|
        let t = $proxies | get $name | get type? | default "unknown"
        let d = $delays  | get -o $name | default 0
        let delay_str = if $delay {
            if $d > 0 { $"  ($d) ms" } else { "  失败/超时" }
        } else { "" }
        let mark = if $name == ($g.now? | default "") {
            "  ← 当前选择"
        } else { "" }
        $"($name) [($t)]($delay_str)($mark)"
    }
}

# 切换当前组选中的节点
export def set [name: string] {
    let encoded = $MIHOMO_GROUP | url encode
    http put $"($MIHOMO_API)/proxies/($encoded)" -H (get-auth) { name: $name } | ignore
    print ""
}

# 模块入口 —— `mihomoctl` 直接显示帮助
export def main [] {
    print "Mihomo Control - Manage Mihomo proxy groups and nodes

Usage:
  mihomoctl <command> [arguments]

Commands:
  groups              Show all proxy groups
  nodes [-d|--delay]  Show available nodes, optionally with delay
  set <node_name>     Switch selected node
  -h, --help          Show this help"
}
