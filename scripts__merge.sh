#!/bin/sh
# 把 config/apps/<项目名>.json 合并进 projects.json。
# 用法: merge.sh <projects.json> <apps 配置目录> <输出文件> [apps.list]
# 打不打包以 apps.list 为准;清单里没有的项目,才看项目文件里的 enabled
set -eu
base="$1"
dir="$2"
out="$3"
list="${4:-}"
tmp=$(mktemp -d)

fail() { echo "[merge] config__apps__$name.json: $1" >&2; exit 1; }

cp "$base" "$out"
: > "$tmp/list"
: > "$tmp/switch"
: > "$tmp/found"

# 读取清单,每行 项目名=true 或 false
if [ -n "$list" ] && [ -f "$list" ]; then
  tr -d ' \t\r' < "$list" | grep -v -e '^#' -e '^$' > "$tmp/switch" || true
  while IFS= read -r line; do
    printf '%s\n' "$line" | grep -Eq '^[a-z0-9_-]+=(true|false)$' \
      || { echo "[merge] apps.list 格式错误: $line(应写成 项目名=true 或 项目名=false)" >&2; exit 1; }
    item=${line%%=*}
    [ -f "$dir/$item.json" ] || { echo "[merge] apps.list 里的 $item 没有对应的 config__apps__$item.json" >&2; exit 1; }
  done < "$tmp/switch"
  dup=$(cut -d= -f1 "$tmp/switch" | sort | uniq -d)
  [ -z "$dup" ] || { echo "[merge] apps.list 里重复: $dup" >&2; exit 1; }
fi
if [ -d "$dir" ]; then
  for f in "$dir"/*.json; do
    [ -e "$f" ] || continue
    name=$(basename "$f" .json)
    case "$name" in *[!a-z0-9_-]*) fail "文件名里的项目名只能用小写字母、数字、- 和 _" ;; esac
    # 只支持独占一行的 // 注释
    grep -v '^[[:space:]]*//' "$f" > "$tmp/$name.json" || true
    jq -e 'type == "object"' "$tmp/$name.json" > /dev/null || fail "JSON 格式错误(检查逗号、引号,注释须单独一行)"

    unknown=$(jq -r '(keys - ["url","image","path","sha256","node","args","memoryMB","env","requireEnv","enabled","port","hostEnv","route","ignore","cron","routes","bin","workdir","envPrefix","originOnlyEnv","wake","wakeWithAuth","ignoreRegex","postStart","dirs","symlinks","templates","files","sleep","idleSeconds"]) | join(", ")' "$tmp/$name.json")
    [ -z "$unknown" ] || fail "不认识的字段: $unknown"
    build=$(sed -n "s/^$name=//p" "$tmp/switch")
    if [ -z "$build" ]; then
      build=$(jq -r '.enabled != false' "$tmp/$name.json")
    fi
    if [ "$build" != true ]; then
      echo "[merge] $name 不打包,跳过"
      continue
    fi
    jq -e '((.url // "") != "") != ((.image // "") != "")' "$tmp/$name.json" > /dev/null || fail "url 和 image 必须且只能填一个"
    jq -e '(.memoryMB | type) == "number" and .memoryMB > 0' "$tmp/$name.json" > /dev/null || fail "memoryMB 必填,且大于 0"
    jq -e --arg n "$name" 'any(.projects[]; .name == $n) | not' "$base" > /dev/null || fail "项目名与 config__projects.json 里的重复"
    echo "$name" >> "$tmp/found"
  done
fi

# 按清单顺序合并;清单里没有的排在后面
{ cut -d= -f1 "$tmp/switch"; cat "$tmp/found"; } | awk '!seen[$0]++' | while IFS= read -r item; do
  if grep -qxF -- "$item" "$tmp/found"; then echo "$item"; fi
done > "$tmp/list"

while read -r name; do
  # port 为 0 或没填时,从 14650 起找一个没被占用的(先避开所有手动指定的端口)
  reserved=$(cat "$tmp"/*.json | jq -s '[.[] | .port // 0 | select(. > 0)]')
  jq --arg n "$name" --argjson reserved "$reserved" --slurpfile a "$tmp/$name.json" '
    $a[0] as $c
    | (.controlPort // 14500) as $control
    | (.listenDefault // "58091" | tonumber) as $listen
    | ([.projects[].port // empty] + [$control, $listen]) as $used
    | (if ($c.port // 0) > 0 then $c.port
       else first(range(14650; 15650) | select(. as $p | ($used + $reserved) | index($p) | not)) end) as $port
    | def fill: walk(if type == "string" then gsub("\\$\\{PORT\\}"; $port | tostring) else . end);
      def pick(v; d): if (v // "") == "" then d else v end;
      ($c.node // "") as $node
    # 这些字段原样交给启动器,写了才带上
    | ["routes","bin","workdir","envPrefix","originOnlyEnv","wake","wakeWithAuth","ignoreRegex","postStart","dirs","symlinks","templates","files","sleep","idleSeconds"] as $extra
    | .groups[$n] = {memoryMB: $c.memoryMB}
    | .projects += [
        {
          name: $n,
          enabled: true,
          group: $n,
          port: $port,
          hostEnv: pick($c.hostEnv; ($n | ascii_upcase | gsub("-"; "_")) + "_HOST"),
          route: pick($c.route; "/" + $n),
          install: {url: ($c.url // ""), image: ($c.image // ""), path: ($c.path // ""), sha256: ($c.sha256 // "")},
          args: ((if $node == "" then [] else [$node] end) + ($c.args // []) | fill),
          env: ({PORT: ($port | tostring), HOST: "127.0.0.1"} + ($c.env // {}) | fill),
          requireEnv: ($c.requireEnv // {}),
          ignore: ($c.ignore // []),
          cron: [($c.cron // [])[]
                 | if $node != "" and (.bin // "") == "" then .args = [$node] + (.args // []) else . end
                 | fill]
        }
        + (if $node == "" then {} else {bin: "/usr/bin/node", workdir: "app"} end)
        + ($c | with_entries(select(.key as $k | $extra | index($k))) | fill)
      ]
  ' "$out" > "$tmp/out" || fail "合并失败,检查字段类型"
  cp "$tmp/out" "$out"
  echo "[merge] 添加项目 $name"
done < "$tmp/list"
rm -rf "$tmp"
