# Deploy บน Render — คู่มือขั้นตอนล่าสุด

> อัปเดต: April 2026  
> Branch: `04_Add_N8N_Handle`  
> Stack: Django 6.0.3 · PostgreSQL (psycopg 3) · Gunicorn · WhiteNoise · paho-mqtt

---

## ภาพรวม Architecture

```
Render Web Service
├── Gunicorn (HTTP)
│   └── Django Admin / API / Dashboard
└── [Optional] MQTT Worker thread (ถ้าเปิด RUN_MQTT_IN_WEBSERVICE=True)

Render Worker Service  ← แนะนำสำหรับ production
└── python manage.py run_mqtt_worker

Supabase / Render PostgreSQL
└── ใช้ร่วมกันทั้ง Web และ Worker
```

---

## ขั้นตอนที่ 1 — เตรียม Code ก่อน Push

### 1.1 ตรวจ requirements.txt
ต้องมีครบ:
```
Django==6.0.3
gunicorn==23.0.0
psycopg[binary]==3.2.13
whitenoise==6.9.0
paho-mqtt==2.1.0
requests==2.32.3
```

### 1.2 ตรวจ settings.py
- `load_env_file(BASE_DIR / '.env')` อยู่บนสุดของไฟล์ ✅
- `build_database_config()` ไม่มี SQLite fallback แล้ว — raise `ImproperlyConfigured` ถ้าไม่มี `DATABASE_URL` ✅
- `USE_WHITENOISE` เปิดอัตโนมัติเมื่อ `DEBUG=False` ✅

### 1.3 Push ขึ้น GitHub
```powershell
git add -A
git commit -m "deploy: ready for Render production"
git push origin 04_Add_N8N_Handle
```

---

## ขั้นตอนที่ 2 — เตรียม Database (PostgreSQL)

**ตัวเลือก A: ใช้ Supabase (ตามที่ตั้งค่าไว้แล้ว)**
- ไม่ต้องทำอะไรเพิ่ม — `DATABASE_URL` ใน `.env` ชี้ไปที่ Supabase แล้ว
- Copy URL จาก Supabase → Project Settings → Database → Connection string (URI)
- Format: `postgresql://postgres.[project-ref]:[password]@aws-1-ap-southeast-2.pooler.supabase.com:6543/postgres`

**ตัวเลือก B: ใช้ Render Managed PostgreSQL**
1. ใน Render Dashboard → New → PostgreSQL
2. ตั้งชื่อ เลือก Region ใกล้ users
3. Copy "Internal Database URL" (ใช้ภายใน Render เร็วกว่า)

---

## ขั้นตอนที่ 3 — สร้าง Web Service บน Render

1. Render Dashboard → **New → Web Service**
2. Connect GitHub repo `thaitechzone/myAPP-Django-AIOTs`
3. เลือก branch ที่จะ deploy (`04_Add_N8N_Handle` หรือ `master`)
4. ตั้งค่า:

| Field | Value |
|-------|-------|
| Runtime | Python 3 |
| Build Command | `pip install -r requirements.txt && python manage.py migrate && python manage.py collectstatic --noinput` |
| Start Command | `gunicorn myproject.wsgi:application --bind 0.0.0.0:$PORT` |

---

## ขั้นตอนที่ 4 — ตั้ง Environment Variables

ไปที่ **Environment** tab ของ Web Service แล้วเพิ่มครบทุกตัวนี้:

### ✅ Required (บังคับ)

| Variable | ค่า | หมายเหตุ |
|----------|-----|----------|
| `SECRET_KEY` | `<random 50+ chars>` | Generate ด้วย `python -c "import secrets; print(secrets.token_urlsafe(50))"` |
| `DEBUG` | `False` | **สำคัญ: ห้ามลืม** |
| `ALLOWED_HOSTS` | `<your-app>.onrender.com` | เพิ่มหลาย domain ด้วยคอมม่า |
| `CSRF_TRUSTED_ORIGINS` | `https://<your-app>.onrender.com` | ต้องมี https:// นำหน้า |
| `DATABASE_URL` | URL จาก Supabase หรือ Render Postgres | รองรับ `postgres://` หรือ `postgresql://` เท่านั้น |

### ⚙️ Optional แต่แนะนำ

| Variable | ค่าแนะนำ | หมายเหตุ |
|----------|----------|----------|
| `DB_CONN_MAX_AGE` | `0` | ใช้ `0` สำหรับ Supabase Pooler (PgBouncer) |
| `DB_SSLMODE` | `require` | Default อยู่แล้ว |
| `SITE_URL` | `https://<your-app>.onrender.com` | ใช้ใน absolute URL generation |
| `USE_WHITENOISE` | `True` | Default เปิดอัตโนมัติเมื่อ DEBUG=False |

### 🔌 MQTT / N8N (ถ้าใช้งาน)

| Variable | ค่า |
|----------|-----|
| `MQTT_BROKER` | `broker.hivemq.com` (หรือ broker ของคุณ) |
| `MQTT_PORT` | `1883` |
| `MQTT_USER` | ถ้ามี |
| `MQTT_PASSWORD` | ถ้ามี |
| `N8N_WEBHOOK_URL` | URL ของ n8n ถ้าใช้ outbound |

### ✅ ค่าที่ทดสอบแล้วบน Host (ใช้งานได้จริง)

ชุดด้านล่างคือค่าหลักที่ยืนยันแล้วว่า deploy ทำงานได้บน Render:

```env
ALLOWED_HOSTS=myapp-django-aiots.onrender.com
DATABASE_URL=postgresql://postgres.zqdybzextauatcgyliwm:xxx@aws-1-ap-southeast-2.pooler.supabase.com:5432/postgres
DB_CONN_MAX_AGE=0
DEBUG=False
DJANGO_SETTINGS_MODULE=myproject.settings
RUN_MQTT_IN_WEBSERVICE=True
SECRET_KEY=xxx
WEB_CONCURRENCY=1
```

หมายเหตุ:
- ค่า `SECRET_KEY` และ password ใน `DATABASE_URL` ต้องเก็บเป็นความลับเสมอ
- แนะนำเพิ่ม `CSRF_TRUSTED_ORIGINS=https://myapp-django-aiots.onrender.com` เพื่อเลี่ยง CSRF error ใน production

---

## ขั้นตอนที่ 5 — เลือกโหมด MQTT Worker

### โหมด A: Worker Service แยก (แนะนำสำหรับ production)

สร้าง **Worker Service** ใหม่บน Render จาก repo เดียวกัน:

| Field | Value |
|-------|-------|
| Build Command | `pip install -r requirements.txt && python manage.py migrate` |
| Start Command | `python manage.py run_mqtt_worker` |

- ใช้ Environment Variables ชุดเดียวกับ Web Service (โดยเฉพาะ `DATABASE_URL`)
- **ไม่ต้องตั้ง** `RUN_MQTT_IN_WEBSERVICE`

### โหมด B: Single Service (Web + MQTT รวมกัน)

เพิ่ม env vars ใน Web Service:

| Variable | Value |
|----------|-------|
| `RUN_MQTT_IN_WEBSERVICE` | `True` |
| `WEB_CONCURRENCY` | `1` |

> ⚠️ **คำเตือน**: `WEB_CONCURRENCY=1` บังคับ — ถ้า scale หลาย process จะเกิด MQTT worker หลายตัวพร้อมกัน  
> โหมดนี้เหมาะกับ hobby/dev เท่านั้น

---

## ขั้นตอนที่ 6 — Deploy และตรวจสอบ

### 6.1 Trigger Deploy
- Render จะ deploy อัตโนมัติเมื่อ push ถ้าเปิด Auto-Deploy
- หรือกด **Manual Deploy** ใน Dashboard

### 6.2 ดู Build Log
Build Command จะรัน:
1. `pip install -r requirements.txt` — ติดตั้ง dependencies
2. `python manage.py migrate` — apply migrations ลง PostgreSQL
3. `python manage.py collectstatic --noinput` — รวม static files

### 6.3 ตรวจสอบหลัง Deploy

| ขั้นตอน | URL / Command |
|---------|---------------|
| เข้าหน้า Admin | `https://<your-app>.onrender.com/admin/` |
| ดู Log ของ Web | Render Dashboard → Web Service → Logs |
| ดู Log ของ Worker | Render Dashboard → Worker Service → Logs |
| ตรวจ MQTT connect | หา log: `Connected to MQTT broker` |

---

## ขั้นตอนที่ 7 — ตั้งค่าหลัง Deploy (Admin)

1. เข้า `https://<your-app>.onrender.com/admin/`
2. Login ด้วย superuser (ถ้ายังไม่มี ให้รัน `python manage.py createsuperuser` ใน Render Shell)
3. ไปที่ **MQTT Settings** → ตั้ง Broker, Port, Topics
4. ไปที่ **N8N Settings** → ตั้ง Webhook URL (ถ้าใช้)
5. ทดสอบ relay control จาก Dashboard

> ⚠️ **Security**: ถ้า admin password เดิมเป็น `admin1234` ให้เปลี่ยนทันทีด้วย:
> ```
> python manage.py changepassword admin
> ```

---

## ขั้นตอนที่ 8 — Checklist ก่อน Go Live

- [ ] `DEBUG=False` ตั้งใน env
- [ ] `SECRET_KEY` เป็น random string ที่แข็งแกร่ง (ไม่ใช่ default)
- [ ] `ALLOWED_HOSTS` มีโดเมน Render ถูกต้อง
- [ ] `CSRF_TRUSTED_ORIGINS` มี `https://` นำหน้าโดเมน
- [ ] `DATABASE_URL` ชี้ไป PostgreSQL (ไม่มี `sqlite://`)
- [ ] `python manage.py migrate` ผ่านใน Build Log
- [ ] หน้า `/admin/` เปิดได้และ login ผ่าน
- [ ] MQTT Worker log แสดง `Connected to MQTT broker`
- [ ] ทดสอบ telemetry จาก ESP32 → Database
- [ ] Admin password เปลี่ยนจาก default แล้ว

---

## Troubleshooting ที่พบบ่อย

### ❌ `ImproperlyConfigured: DATABASE_URL is required`
`DATABASE_URL` ไม่ได้ตั้งใน Render Environment → เพิ่ม env var แล้ว redeploy

### ❌ `ImproperlyConfigured: Unsupported DATABASE_URL scheme: sqlite`
มี `DATABASE_URL=sqlite:///...` ตกค้างอยู่ → แก้ให้เป็น `postgresql://...`

### ❌ Static files ไม่โหลด (CSS หาย)
- ตรวจว่า `python manage.py collectstatic` รันใน Build Command
- ตรวจว่า `USE_WHITENOISE=True` หรือ `DEBUG=False` (เปิดอัตโนมัติ)

### ❌ CSRF Error เมื่อ submit form
เพิ่ม `CSRF_TRUSTED_ORIGINS=https://<your-app>.onrender.com` ใน env

### ❌ Worker ไม่เชื่อม MQTT
- ตรวจ log ของ Worker Service
- ตรวจ MQTT Settings ใน Admin ว่า Broker/Port ถูกต้อง
- ตรวจว่า Broker ไม่บล็อค connection จาก IP ของ Render

### ❌ `OperationalError: SSL connection required`  
เพิ่ม `DB_SSLMODE=require` ใน env (หรือตรวจว่า `DATABASE_URL` มี `?sslmode=require` ต่อท้าย)

---

## Quick Reference — Environment Variables ครบชุด

```env
# Required
SECRET_KEY=xxx
DEBUG=False
ALLOWED_HOSTS=myapp-django-aiots.onrender.com
CSRF_TRUSTED_ORIGINS=https://myapp-django-aiots.onrender.com
DATABASE_URL=postgresql://postgres.zqdybzextauatcgyliwm:xxx@aws-1-ap-southeast-2.pooler.supabase.com:5432/postgres
DJANGO_SETTINGS_MODULE=myproject.settings

# Database tuning
DB_CONN_MAX_AGE=0
DB_SSLMODE=require

# MQTT Worker mode (เลือกอย่างใดอย่างหนึ่ง)
RUN_MQTT_IN_WEBSERVICE=True
WEB_CONCURRENCY=1

# Optional
SITE_URL=https://myapp-django-aiots.onrender.com
N8N_WEBHOOK_URL=https://your-n8n.com/webhook/xxx
```

---

## Deploy บน Ubuntu Server ด้วย Docker Compose

แนวทางนี้เหมาะกับ VPS หรือเครื่อง Ubuntu ที่ติดตั้ง Docker และ Docker Compose plugin แล้ว โดยให้แยก 2 containers:

- `web` สำหรับ Django + Gunicorn
- `worker` สำหรับ `python manage.py run_mqtt_worker`

โครงนี้ตรงกับสถาปัตยกรรม production ของโปรเจกต์มากกว่าโหมด single-service เพราะลดปัญหา worker ซ้ำและ restart แยกกันได้

### 1. เตรียม server

ถ้ายังไม่มี Git:

```bash
sudo apt update
sudo apt install -y git
```

ตรวจว่า Docker ใช้งานได้:

```bash
docker --version
docker compose version
```

### 2. clone โปรเจกต์ลง server

```bash
cd /opt
sudo git clone <your-repo-url> myapp
sudo chown -R $USER:$USER /opt/myapp
cd /opt/myapp
```

### 3. สร้างไฟล์ `.env`

ใช้ `.env.example` เป็นต้นแบบ:

```bash
cp .env.example .env
nano .env
```

ค่าที่ควรแก้ขั้นต่ำ:

```env
SECRET_KEY=<your-strong-secret>
DEBUG=False
ALLOWED_HOSTS=example.com,www.example.com,<server-ip>
CSRF_TRUSTED_ORIGINS=https://example.com,https://www.example.com
SITE_URL=https://example.com
DATABASE_URL=postgresql://<user>:<password>@<host>:5432/<db>
DB_CONN_MAX_AGE=600
DB_SSLMODE=require
RUN_MQTT_IN_WEBSERVICE=False
MQTT_BROKER=<your-broker>
MQTT_PORT=1883
MQTT_USER=
MQTT_PASSWORD=
```

ข้อสำคัญ:

- ถ้าใช้ Docker worker แยก ให้คง `RUN_MQTT_IN_WEBSERVICE=False`
- `DATABASE_URL` ต้องเป็น PostgreSQL เท่านั้น
- ถ้าใช้โดเมนจริง ต้องใส่ `CSRF_TRUSTED_ORIGINS` เป็น `https://...`

### 4. build และ start containers

```bash
docker compose build
docker compose up -d
```

container `web` จะรันขั้นตอนนี้ให้เองก่อน start Gunicorn:

- `python manage.py migrate --noinput`
- `python manage.py collectstatic --noinput`

หมายเหตุ:

- ค่าเริ่มต้นใน `docker-compose.yml` bind web ไว้ที่ `127.0.0.1:8000` เพื่อให้ใช้งานหลัง reverse proxy
- ถ้าจะทดสอบเข้าเว็บตรงจาก IP ชั่วคราว ให้เปลี่ยนเป็น `8000:8000`

### 5. ตรวจสอบสถานะ

```bash
docker compose ps
docker compose logs -f web
docker compose logs -f worker
```

สิ่งที่ควรเห็น:

- `web` ขึ้นปกติและ bind ที่ port `8000`
- `worker` log ว่าเชื่อม MQTT broker สำเร็จ

### 6. เปิดใช้งานผ่าน reverse proxy

ถ้าจะใช้งานจริง แนะนำไม่เปิด port `8000` ตรง ๆ ผ่านอินเทอร์เน็ตนาน ๆ แต่ให้ใช้ Nginx หรือ Caddy หน้า Docker อีกชั้นเพื่อทำ TLS/HTTPS

ตัวอย่าง Nginx ฝั่ง host:

```nginx
server {
	server_name example.com www.example.com;

	location / {
		proxy_pass http://127.0.0.1:8000;
		proxy_set_header Host $host;
		proxy_set_header X-Real-IP $remote_addr;
		proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
		proxy_set_header X-Forwarded-Proto https;
	}
}
```

จากนั้นออก certificate ด้วย Let's Encrypt ตาม flow ปกติของ Nginx/Caddy

### 7. คำสั่งใช้งานประจำวัน

deploy เวอร์ชันใหม่:

```bash
cd /opt/myapp
git pull
docker compose build
docker compose up -d
```

ถ้าต้องการสั่ง deploy ด้วยคำสั่งเดียว ใช้สคริปต์ [deploy.sh](deploy.sh) ที่ root ของโปรเจกต์:

```bash
cd /opt/myapp
chmod +x deploy.sh
./deploy.sh
```

ถ้าจะ deploy branch อื่น:

```bash
./deploy.sh main
```

สิ่งที่สคริปต์ทำให้:

- เช็กว่า `git`, `docker`, `.env`, และ `docker-compose.yml` พร้อมใช้งาน
- ปฏิเสธการ deploy ถ้าใน repo มี uncommitted changes
- `git fetch --all --prune`
- `git pull origin <branch>`
- `docker compose up -d --build --remove-orphans`
- แสดง `docker compose ps` และ tail log ของ `web` กับ `worker`

restart เฉพาะ worker:

```bash
docker compose restart worker
```

เข้า shell ของ web container:

```bash
docker compose exec web sh
```

สร้าง superuser:

```bash
docker compose exec web python manage.py createsuperuser
```

### 8. Checklist สำหรับ production บน Ubuntu

1. ตั้ง `DEBUG=False`
2. ใช้ `SECRET_KEY` ใหม่ที่ไม่ซ้ำกับ dev
3. ตั้ง `ALLOWED_HOSTS` และ `CSRF_TRUSTED_ORIGINS` ให้ตรงโดเมนจริง
4. ใช้ PostgreSQL ที่เข้าถึงได้จาก server
5. แยก `worker` ออกจาก `web`
6. มี reverse proxy + HTTPS หน้า container
7. เปิดเฉพาะ port ที่จำเป็นใน firewall เช่น `80/443`
8. ตรวจ log ของ `worker` หลัง deploy ทุกครั้ง

### 9. ไฟล์ที่เพิ่มใน repo สำหรับวิธีนี้

- `Dockerfile`
- `docker-compose.yml`
- `docker/web-entrypoint.sh`
- `.dockerignore`

ใช้ image เดียวกันทั้ง `web` และ `worker` เพื่อลดความซ้ำซ้อนเวลา build และ deploy
