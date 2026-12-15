# Proxmox PostgreSQL 17 + PgBouncer (OpenTofu + Ansible)

Инфраструктура как код (IaC) для развертывания выделенного сервера баз данных **PostgreSQL 17** в связке с пулером соединений **PgBouncer** в Docker на базе **Debian 13** в среде **Proxmox VE**.

Конфигурация оптимизирована под высокую транзакционную нагрузку почтового кластера и работу в изолированной внутренней сети (VLAN) через локальный HTTP/HTTPS-прокси.

---

## Структура проекта

```text
.
├── main.tf                    # Конфигурация ВМ и Cloud-Init для OpenTofu
├── cloud-init.yaml.tftpl      # Шаблон первичной настройки ОС (юзер, SSH, базовый UFW)
├── terraform.tfvars.example   # Пример файла переменных (скопировать в terraform.tfvars)
├── ansible/
│   ├── hosts.ini              # Инвентарь Ansible (в .gitignore, создается вручную)
│   ├── security.yml           # Настройка прокси для APT, UFW, Fail2ban и тюнинг ядра
│   └── pgsql.yml              # Установка Docker, прокси для демона, PostgreSQL 17 + PgBouncer и бэкапы
└── .gitignore                 # Исключение секретов, стейта и инвентаря из Git
```

---

## Быстрый старт (развертывание с нуля)

### 1. Подготовка переменных OpenTofu
Скопируйте шаблон переменных и заполните своими данными (ID, IP, VLAN, ресурсы ВМ, токен Proxmox и пароли):
```bash
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars
```

### 2. Создание виртуальной машины
```bash
tofu init
tofu plan
tofu apply
```

### 3. Подготовка инвентаря Ansible
Создайте файл `ansible/hosts.ini` (добавлен в `.gitignore`, в репозиторий не попадает):
```ini
[db]
db-pgsql-01

[db:vars]
ansible_host=192.168.22.41
ansible_user=admin
ansible_password=<ПАРОЛЬ_ВМ>
ansible_become_password=<ПАРОЛЬ_ВМ>
```

### 4. Настройка безопасности и сети
Пропишите адрес локального прокси в `ansible/security.yml` (если ВМ находится в изолированном VLAN без прямого выхода в интернет) и запустите плейбук:
```bash
cd ansible
ANSIBLE_HOST_KEY_CHECKING=False ansible-playbook -i hosts.ini security.yml
```

### 5. Развертывание PostgreSQL 17 и PgBouncer
Укажите имя базы (`pg_db_name`), пользователя (`pg_user`), пароль (`pg_password`) и разрешенные подсети (`db_allowed_cidrs`) в файле `ansible/pgsql.yml`, затем выполните:
```bash
ANSIBLE_HOST_KEY_CHECKING=False ansible-playbook -i hosts.ini pgsql.yml
```

---

## Параметры подключения и обслуживание

* **Прямое подключение к PostgreSQL (миграции, администрирование):** `<IP_БД>:5432`
* **Подключение через пулер PgBouncer (для почтовых воркеров):** `<IP_БД>:6432` (`POOL_MODE = transaction`, лимит до 1000 клиентских подключений)
* **Директория данных и конфигов на ВМ:** `/opt/pgsql/data` и `/opt/pgsql/postgresql.conf`
* **Автоматические бэкапы:** настроены через `cron` ежедневно в **03:00** (`pg_dumpall` в `/opt/pgsql/backups/`, глубина хранения — **7 дней**).

### Проверка состояния на сервере БД
```bash
sudo docker ps
sudo docker exec -it mail-postgres psql -U mailadmin -d mailserver -c "SELECT version();"
```
