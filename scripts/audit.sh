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
printf 'Passed %s, failed %s\n' "$pass" "$fail"
[[ $fail -eq 0 ]]
