# Kethe MySQL 全量备份与恢复

## 备份安排

生产库 `kethe` 运行在 `qyhever` 宿主机的 MySQL 8.4.11，后端容器通过宿主机网络访问 `localhost:3306`。截至 2026-11-23，生产库有 14 张 InnoDB 表，表和索引约占 2.1 MiB。`qyhever` 的 root 账号已能通过 SSH 别名 `kr` 免交互连接异地服务器。核对时，`kr` 的 `/opt` 所在磁盘约剩 7.8 GiB。

| 节点 | 备份目录 | 保留期限 |
| --- | --- | --- |
| `qyhever` | `/data/backups/mysql/kethe` | 14 天，未确认异地上传的副本继续保留 |
| `kr` | `/opt/kethe-backup` | 90 天 |

每天北京时间 03:00 导出一次。每份快照独立存放，目录名使用 UTC 时间，包含压缩 SQL 和 SHA-256 校验文件。每小时第 15 分钟补传待上传的副本。连续成功时，两次全量快照的间隔约为 24 小时。恢复范围包括 `kethe` 的表、数据、视图、触发器、例程和事件。MySQL 实例账号、服务器配置、二进制日志和应用上传文件需各自备份。

`--single-transaction` 为 InnoDB 数据提供一致性快照。导出期间避开数据库迁移和其他 DDL 操作。`--no-tablespaces` 和 `--set-gtid-purged=OFF` 分别省略表空间定义和 GTID 恢复语句。 [MySQL 8.4 mysqldump 文档](https://dev.mysql.com/doc/refman/8.4/en/mysqldump.html)

## 首次配置

在 `qyhever` 用 MySQL 管理员账号执行以下 SQL。将 MySQL 生成的密码直接填入本机配置文件。MySQL 8.4 的 `--routines` 要求全局 `SELECT`，该备份账号因此可读取同一实例中的其他库。将账号限制于本机 TCP 连接，并仅用于备份。 [MySQL 8.4 mysqldump 权限说明](https://dev.mysql.com/doc/refman/8.4/en/mysqldump.html)

```sql
CREATE USER 'kethe_backup'@'127.0.0.1' IDENTIFIED BY RANDOM PASSWORD;
GRANT SELECT ON *.* TO 'kethe_backup'@'127.0.0.1';
GRANT SHOW VIEW, TRIGGER, EVENT ON `kethe`.* TO 'kethe_backup'@'127.0.0.1';
```

以下命令在 `qyhever` 的 root shell 中执行，用于准备目录和检查当前 SSH 别名。备份目录及日志仅向 root 开放。

```bash
umask 077
install -d -m 0755 /etc/mysql /opt/scripts
install -d -m 0700 /data/backups/mysql/kethe
touch /etc/mysql/kethe-backup.cnf /var/log/kethe-mysql-backup.log
chmod 0600 /etc/mysql/kethe-backup.cnf /var/log/kethe-mysql-backup.log
ssh -o BatchMode=yes -o StrictHostKeyChecking=yes kr \
  'install -d -m 0700 /opt/kethe-backup && df -h /opt/kethe-backup'
```

编辑 `/etc/mysql/kethe-backup.cnf`，将 `YOUR_SECRET` 换成实际密码。密码中的反斜杠按 MySQL 选项文件语法写为两个反斜杠。 [MySQL 选项文件语法](https://dev.mysql.com/doc/refman/8.4/en/option-files.html)

```ini
[client]
host=127.0.0.1
port=3306
protocol=tcp
user=kethe_backup
password="YOUR_SECRET"
```

验证实际匹配的是 `kethe_backup@127.0.0.1`，并确认当前所有业务表均使用 InnoDB。

```bash
mysql --defaults-file=/etc/mysql/kethe-backup.cnf --no-login-paths --database=kethe \
  --execute="SELECT CURRENT_USER(), DATABASE(), @@version;
    SELECT ENGINE, COUNT(*) FROM information_schema.TABLES
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_TYPE = 'BASE TABLE' GROUP BY ENGINE;"
```

## 备份脚本

保存为 `qyhever` 上的 `/opt/scripts/kethe-mysql-backup.sh`。默认模式生成新快照并上传所有待传副本。`--upload-only` 复用已有副本。两种模式共用本机锁。

```bash
#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

LOCAL_DIR=/data/backups/mysql/kethe
REMOTE_DIR=/opt/kethe-backup
REMOTE_HOST=kr
MYSQL_CONFIG=/etc/mysql/kethe-backup.cnf
ARCHIVE_PATTERN='kethe_[0-9]{8}_[0-9]{6}_[0-9]{9}'
SSH=(ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=10
  -o ServerAliveInterval=15 -o ServerAliveCountMax=3)

log() {
  printf '[%s] %s\n' "$(date -Is)" "$*"
}

trap 'log "执行失败（退出码 $?，行号 $LINENO）" >&2' ERR

mode=${1:-}
if (( $# > 1 )) || [[ -n $mode && $mode != --upload-only ]]; then
  printf 'Usage: %s [--upload-only]\n' "$0" >&2
  exit 2
fi

install -d -m 0700 "$LOCAL_DIR" "$LOCAL_DIR/.incoming"
exec 9>"$LOCAL_DIR/.backup.lock"
if ! flock -n 9; then
  log "已有任务运行，本次跳过"
  exit 0
fi

create_backup() (
  name="kethe_$(date -u +%Y%m%d_%H%M%S_%N)"
  stage=$(mktemp -d "$LOCAL_DIR/.incoming/$name.XXXXXXXX")
  trap 'rm -rf -- "$stage"' EXIT
  cd "$stage"

  mysqldump --defaults-file="$MYSQL_CONFIG" --no-login-paths \
    --single-transaction --quick --routines --triggers --events \
    --no-tablespaces --set-gtid-purged=OFF --databases kethe \
    | gzip > "$name.sql.gz"
  gzip -t "$name.sql.gz"
  sha256sum "$name.sql.gz" > "$name.sql.gz.sha256"
  sha256sum -c --quiet "$name.sql.gz.sha256"
  [[ ! -e "$LOCAL_DIR/$name" ]]
  mv -T -- "$stage" "$LOCAL_DIR/$name"
  log "本机备份完成 $name"
)

upload_backup() {
  local archive=$1 name=${1##*/} file digest stage
  file="$name.sql.gz"
  # 函数由 if 调用，逐步检查退出状态。
  (cd "$archive" && sha256sum -c --quiet "$file.sha256") || return 1
  digest=$(sha256sum < "$archive/$file") || return 1
  digest=${digest%% *}

  stage=$("${SSH[@]}" "$REMOTE_HOST" bash -s -- "$REMOTE_DIR" "$name" <<'REMOTE'
set -euo pipefail
umask 077
install -d -m 0700 "$1" "$1/.incoming"
mktemp -d "$1/.incoming/$2.XXXXXXXX"
REMOTE
  ) || return 1

  if [[ ! $stage =~ ^$REMOTE_DIR/\.incoming/$name\.[[:alnum:]]{8}$ ]]; then
    log "异地临时目录路径不符合预期 $name" >&2
    return 1
  fi
  if ! RSYNC_RSH="${SSH[*]}" rsync -t --chmod=F600 --timeout=60 -- \
    "$archive/$file" "$archive/$file.sha256" "$REMOTE_HOST:$stage/"; then
    "${SSH[@]}" "$REMOTE_HOST" rm -rf -- "$stage" || log "异地临时目录等待自动清理 $stage" >&2
    return 1
  fi

  "${SSH[@]}" "$REMOTE_HOST" bash -s -- "$REMOTE_DIR" "$name" "$stage" "$digest" <<'REMOTE' || return 1
set -euo pipefail
umask 077
base=$1 name=$2 stage=$3 digest=$4
file="$name.sql.gz"
final="$base/$name"
trap 'rm -rf -- "$stage"' EXIT

verify() (
  cd "$1"
  if [[ $(cat "$file.sha256") != "$digest  $file" ]]; then
    printf 'SHA-256 清单与本机不一致 %s\n' "$1" >&2
    exit 1
  fi
  sha256sum -c --quiet "$file.sha256"
  gzip -t "$file"
)

exec 9>"$base/.publish.lock"
flock -w 30 9
if [[ -e $final ]]; then
  verify "$final"
else
  verify "$stage"
  touch -r "$stage/$file" "$stage"
  mv -T -- "$stage" "$final"
fi
REMOTE

  touch -- "$archive/.uploaded" || return 1
  log "异地校验完成 $name"
}

prune_local() {
  local archive name expired
  for archive in "$LOCAL_DIR"/kethe_*; do
    name=${archive##*/}
    [[ -d $archive && $name =~ ^$ARCHIVE_PATTERN$ && -f $archive/.uploaded ]] || continue
    expired=$(find "$archive/$name.sql.gz" -type f -mtime +13 -print)
    if [[ -n $expired ]]; then
      rm -rf -- "$archive"
      log "已清理本机到期备份 $name"
    fi
  done
  find "$LOCAL_DIR/.incoming" -mindepth 1 -maxdepth 1 -type d \
    -name 'kethe_*' -mtime +0 -exec rm -rf -- {} +
}

prune_remote() {
  "${SSH[@]}" "$REMOTE_HOST" bash -s -- "$REMOTE_DIR" "'$ARCHIVE_PATTERN'" <<'REMOTE'
set -euo pipefail
umask 077
base=$1 pattern=$2
[[ -d $base/.incoming ]] || exit 0
exec 9>"$base/.publish.lock"
flock -w 30 9
find "$base" -regextype posix-extended -mindepth 1 -maxdepth 1 -type d \
  -regex ".*/$pattern" -mtime +89 -print -exec rm -rf -- {} +
find "$base/.incoming" -mindepth 1 -maxdepth 1 -type d \
  -name 'kethe_*' -mtime +0 -exec rm -rf -- {} +
REMOTE
}

if [[ $mode != --upload-only ]]; then
  create_backup
fi

failed=0
for archive in "$LOCAL_DIR"/kethe_*; do
  name=${archive##*/}
  [[ -d $archive && $name =~ ^$ARCHIVE_PATTERN$ && ! -f $archive/.uploaded ]] || continue
  if ! upload_backup "$archive"; then
    log "异地上传或校验失败，已保留本机备份 $name" >&2
    failed=1
  fi
done

prune_local
if [[ $mode != --upload-only ]]; then
  if ! prune_remote; then
    log "异地到期清理失败" >&2
    failed=1
  fi
fi
exit "$failed"
```

脚本仅以 `kethe_` 时间戳目录为到期清理对象。异地目录存放成功副本，`.incoming` 存放尚未发布的临时副本，遗留超过 24 小时的临时目录随清理任务处理。若 `kr` 上已有同名副本且校验失败，脚本保留原副本和本机文件。将异常的异地目录移到备份根目录之外，再运行补传并确认校验结果。网络或磁盘故障恢复后，可直接执行 `--upload-only`。

## 定时任务与日常检查

首次启用前，在 `qyhever` 检查语法并手动执行一次。记录日志中的快照目录名，在两台机器分别进入对应目录，运行 `sha256sum -c -- *.sha256` 和 `gzip -t -- *.sql.gz`，核对两端清单中的摘要一致。再执行一次 `--upload-only`，确认任务能复用已有状态。

```bash
chmod 0700 /opt/scripts/kethe-mysql-backup.sh
bash -n /opt/scripts/kethe-mysql-backup.sh
/opt/scripts/kethe-mysql-backup.sh >> /var/log/kethe-mysql-backup.log 2>&1
tail -n 30 /var/log/kethe-mysql-backup.log
/opt/scripts/kethe-mysql-backup.sh --upload-only
```

将以下内容保存为 `qyhever` 上的 `/etc/cron.d/kethe-mysql-backup`，文件属主为 root，权限为 `0644`，末尾保留换行。使用当前服务器时区 `Asia/Shanghai`，通过 `systemctl is-active crond` 确认服务状态。

```cron
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
0 3 * * * root /opt/scripts/kethe-mysql-backup.sh >> /var/log/kethe-mysql-backup.log 2>&1
15 * * * * root /opt/scripts/kethe-mysql-backup.sh --upload-only >> /var/log/kethe-mysql-backup.log 2>&1
```

将以下配置保存为 `qyhever` 上的 `/etc/logrotate.d/kethe-mysql-backup`。

```text
/var/log/kethe-mysql-backup.log {
    weekly
    rotate 8
    missingok
    notifempty
    compress
    delaycompress
    create 0600 root root
}
```

次日检查日志中的「本机备份完成」和「异地校验完成」是否对应同一个每日快照。若 04:15 后仍无当天的异地副本，检查近几次执行的日志、SSH 连通性和两端剩余空间。修复后运行 `--upload-only`，核对最近一次异地成功时间和对应的 SHA-256 校验结果。

```bash
tail -n 60 /var/log/kethe-mysql-backup.log
df -h /data/backups/mysql/kethe
ssh -o BatchMode=yes -o StrictHostKeyChecking=yes kr \
  'df -h /opt/kethe-backup; ls -1dt /opt/kethe-backup/kethe_* 2>/dev/null | head -5'
```

## 恢复演练

从可连接 `kr` 的 Linux 主机取回指定快照到独立恢复目录。将 `SNAPSHOT` 替换为 `kr` 上的一份已发布目录，并记录它对应的 UTC 恢复时间。

```bash
set -euo pipefail
umask 077
SNAPSHOT=kethe_20261122_190000_000000000
WORK_DIR=$(mktemp -d "${TMPDIR:-/tmp}/kethe-restore.XXXXXXXX")
rsync -rt -e 'ssh -o BatchMode=yes -o StrictHostKeyChecking=yes' -- \
  "kr:/opt/kethe-backup/$SNAPSHOT/" "$WORK_DIR/"
cd "$WORK_DIR"
sha256sum -c -- "$SNAPSHOT.sql.gz.sha256"
gzip -t -- "$SNAPSHOT.sql.gz"
```

准备一个隔离的空 MySQL 8.4 实例，关闭事件调度器。用专用配置文件 `/etc/mysql/kethe-restore.cnf` 指向该实例，文件权限设为 `0600`。备份包含 `CREATE DATABASE`、`USE kethe` 和表重建语句，导入前应确认目标主机、端口和库状态。检查备份中的 `DEFINER`，为需要的对象在隔离实例中准备对应账号及对象权限，并使用有权创建相应 `DEFINER` 对象的恢复账号。 [MySQL 8.4 存储对象访问控制](https://dev.mysql.com/doc/refman/8.4/en/stored-objects-security.html)

```bash
RESTORE_CNF=/etc/mysql/kethe-restore.cnf
mysql --defaults-file="$RESTORE_CNF" --no-login-paths \
  --execute="SELECT @@hostname, @@port, @@event_scheduler;
    SHOW DATABASES LIKE 'kethe';"
```

确认连接的是隔离实例、事件调度器已关闭，且查询未返回 `kethe` 库后，执行导入。

```bash
set -euo pipefail
gzip -dc -- "$SNAPSHOT.sql.gz" \
  | mysql --defaults-file="$RESTORE_CNF" --no-login-paths

mysql --defaults-file="$RESTORE_CNF" --no-login-paths --database=kethe \
  --execute="SHOW FULL TABLES;
    SELECT COUNT(*) AS users FROM users;
    SELECT COUNT(*) AS accounts FROM accounts;
    SELECT COUNT(*) AS transactions FROM transactions;
    SELECT COUNT(*) AS category_icon_resources FROM category_icon_resources;
    SHOW TRIGGERS;
    SHOW PROCEDURE STATUS WHERE Db = 'kethe';
    SHOW FUNCTION STATUS WHERE Db = 'kethe';
    SHOW EVENTS;"
```

核对表和视图清单，查询视图以验证其 `DEFINER` 权限，并把关键表行数与恢复点的可用记录比对。记录快照名称、导入耗时和验证结果，作为这份备份可恢复的依据。
