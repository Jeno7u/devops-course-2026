#!/usr/bin/env bash
# Run as devops on the course VM. Only status queries require sudo.
set -uo pipefail
export LC_ALL=C
pass=0 fail=0
check() {
    local label=$1 expected=$2 actual=$3
    if [[ "$actual" == "$expected" ]]; then
        printf 'OK    %s = %s\n' "$label" "$actual"
        ((++pass))
    else
        printf 'FAIL  %s = %s (expected %s)\n' "$label" "$actual" "$expected"
        ((++fail))
    fi
}
echo '[1] SSH'
settings=$(sudo -n /usr/sbin/sshd -T -C lport=2222) || exit 1
get() { awk -v key="$1" '$1==key {print $2;exit}' <<<"$settings"; }
check PermitRootLogin no "$(get permitrootlogin)"
check PasswordAuthentication no "$(get passwordauthentication)"
check Port 2222 "$(get port)"
check MaxAuthTries 3 "$(get maxauthtries)"
echo '[2] UFW'
firewall=$(sudo -n /usr/sbin/ufw status verbose) || exit 1
check UFW active "$(awk '/^Status:/{print $2}' <<<"$firewall")"
check Incoming deny "$(awk '/^Default:/{print $2}' <<<"$firewall")"
echo '[3] Users'
awk -F: '$3>=1000 && $3<65534 {print $1, $3}' /etc/passwd
echo '[4] Nginx'
check nginx active "$(systemctl is-active nginx)"
check config 0 "$(sudo -n /usr/sbin/nginx -t >/dev/null 2>&1; echo $?)"
check certificate 0 "$(openssl x509 -in /etc/ssl/certs/devops.crt -noout \
    -checkend "${MIN_CERT_SECONDS:-2592000}" >/dev/null; echo $?)"
check writable 0 "$(find /var/www/devops-site -perm -o+w -print |wc -l)"
check key 600 "$(sudo -n /usr/bin/stat -c %a /etc/ssl/private/devops.key)"
echo '[5] Docker Compose'
cd "$HOME/app" || exit 1
check docker active "$(systemctl is-active docker)"
db=$(docker compose ps -q db)
check postgres healthy "$(docker inspect -f '{{.State.Health.Status}}' "$db")"
check loopback 127.0.0.1:5000 "$(docker compose port app 5000)"
check public_sockets 0 "$(ss -H -ltn | awk '$4 ~ /:(5000|5432)$/ && $4 !~ /^127[.]0[.]0[.]1:/ {n++} END{print n+0}')"
check private_db "" "$(docker compose port db 5432 2>/dev/null | sed '/^:0$/d')"
check env 600 "$(stat -c '%a' .env)"
check health ok "$(curl --noproxy '*' -fsS --max-time 4 --resolve devops.local:443:127.0.0.1 \
    --cacert /etc/ssl/certs/devops.crt https://devops.local/app/health)"
printf 'Passed %s, failed %s\n' "$pass" "$fail"
[[ $fail -eq 0 ]]
