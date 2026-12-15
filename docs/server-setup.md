# Конфигурация учебного сервера

## 1. Виртуальная машина
Ubuntu Server 24.04 LTS, Multipass, 2 vCPU, 2 ГиБ ОЗУ, диск 25 ГиБ.
Учебная машина devops-infra отделена от исходной devops-vm. Имя узла в гостевой ОС devops-vm.
После установки нужны openssh-server, ufw, rsync, ca-certificates, curl и avahi-daemon.

## 2. Сетевые интерфейсы
Вместо двух сетей VirtualBox используется частная сеть Multipass на macOS.
enp0s1 получает адрес по DHCP. Узнать его можно командой `multipass info devops-infra`.
При проверке использовался 192.168.252.3/24. Внешний доступ идёт через NAT.
В /etc/hosts гостя сопоставить 127.0.1.1 с devops-vm.devops.local и devops-vm.
В секции [server] файла /etc/avahi/avahi-daemon.conf установить host-name=devops.
После перезапуска avahi-daemon macOS разрешает devops.local по mDNS.

## 3. Доступ с хоста
Клиент подключается прямо к частному адресу ВМ. Проброс порта через VirtualBox не требуется.
Для псевдонима devops в настройках SSH указать HostName с фактическим IP, User devops,
Port 2222, IdentitiesOnly yes и IdentityFile с локальным путём к отдельному учебному ключу.
Сверить отпечаток ключа хоста из консоли ВМ. На новом экземпляре не использовать старый known_hosts.

## 4. Учётные записи
ubuntu используется Multipass. Пользователь devops состоит в группе sudo.
Создать новую пару Ed25519 на клиенте. Поместить только открытый ключ в
/home/devops/.ssh/authorized_keys. Владелец devops, права каталога 700 и файла 600.
До переключения проверить вход по ключу на исходном порту.

## 5. Служба SSH
В /etc/ssh/sshd_config.d/00-devops.conf задать Port 2222 и отдельной строкой Port 22,
PermitRootLogin no, PasswordAuthentication no, PubkeyAuthentication yes, PermitEmptyPasswords no,
MaxAuthTries 3, LoginGraceTime 30, X11Forwarding no, ClientAliveInterval 300 и ClientAliveCountMax 2.
В конце /etc/ssh/sshd_config ограничить пользователей через Match LocalPort 2222 и AllowUsers devops,
затем Match LocalPort 22 и AllowUsers ubuntu. Порт 22 оставлен для управления через Multipass.
Проверить sshd -t и sshd -T -C lport=2222. Отключить ssh.socket, включить ssh.service.
Держать консоль открытой до проверки нового подключения.

## 6. Межсетевой экран
UFW ограничивает входящие по умолчанию, исходящие разрешены. До включения разрешить
управление SSH на 22/tcp только с адреса шлюза Multipass и установить limit на 2222/tcp.
Разрешить 80 и 443/tcp, mDNS на 224.0.0.251:5353/udp через enp0s1.
Проверить ufw status verbose и вход во второй сессии.
Сценарий scripts/audit.sh требует прав на просмотр sshd -T и ufw status verbose.
Проверять код завершения даже при успешной печати отчёта.

## 7. Снимки
В Multipass префикс s нужен для имени снимка.
- s01-clean-install — до создания пользователя devops.
- s02-keys-configured — после успешного входа по ключу.
- s03-ssh-hardened — после проверки ограничений входа до включения UFW.


## 8. Веб-сервер
Пакет nginx, ресурс /etc/nginx/sites-available/devops-site, ссылка в sites-enabled.
Отключить default. Корень /var/www/devops-site принадлежит devops, каталоги 755, файлы 644.
Для devops.local на 80 настроен ответ 301, на 443 — TLS 1.2/1.3, index.html, 404.html.
Открытый сертификат /etc/ssl/certs/devops.crt (644), закрытый ключ /etc/ssl/private/devops.key
(600, root). Создать на сервере от root на 365 дней:

    openssl req -x509 -nodes -days 365 -newkey rsa:2048 -sha256 \
      -subj '/CN=devops.local' -addext 'subjectAltName=DNS:devops.local' \
      -keyout /etc/ssl/private/devops.key -out /etc/ssl/certs/devops.crt

Применить после nginx -t через systemctl reload nginx. Снимок s04-nginx-https.
Скопировать только открытый сертификат на клиент в ~/devops.crt.
Из чистой рабочей копии выполнить scripts/deploy.sh --dry-run и затем scripts/deploy.sh.
Для нестандартных путей задать COURSE_SSH_CONFIG и COURSE_CA.
На сервере scripts/audit.sh проверяет в том числе nginx -t и права ключа через sudo.
