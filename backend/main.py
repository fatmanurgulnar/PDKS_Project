
from pydantic import BaseModel
from database import get_connection
import uuid
from apscheduler.schedulers.background import BackgroundScheduler
from datetime import datetime, date, time,timedelta
import xml.etree.ElementTree as ET
from xml.dom import minidom
import calendar
from fastapi import FastAPI, Response

app = FastAPI()
scheduler = BackgroundScheduler()

def close_unfinished_attendances():
    conn = get_connection()
    cursor = conn.cursor()

    try:
        today = datetime.now().date()
        fake_checkout = datetime.combine(today, time(23, 59, 59))

        # Bugün resmî tatil mi?
        cursor.execute("""
            SELECT HolidayName
            FROM OfficialHolidays
            WHERE HolidayDate = ?
        """, (today,))

        holiday = cursor.fetchone()
        is_official_holiday = holiday is not None

        # Açık kalan kayıtları bul
        cursor.execute("""
            SELECT UserId
            FROM AttendanceLogs
            WHERE WorkDate = ?
              AND FirstCheckIn IS NOT NULL
              AND LastCheckOut IS NULL
        """, (today,))

        open_records = cursor.fetchall()

        for record in open_records:
            user_id = record[0]

            # Son hareketin şubesini al
            cursor.execute("""
                SELECT TOP 1 BranchId
                FROM AttendanceMovements
                WHERE UserId = ?
                  AND WorkDate = ?
                ORDER BY MovementTime DESC
            """, (
                user_id,
                today
            ))

            last_movement = cursor.fetchone()
            branch_id = last_movement[0] if last_movement else None

            # Otomatik çıkış hareketi ekle
            cursor.execute("""
                INSERT INTO AttendanceMovements (
                    UserId,
                    BranchId,
                    MovementType,
                    MovementTime,
                    WorkDate
                )
                VALUES (?, ?, ?, ?, ?)
            """, (
                user_id,
                branch_id,
                "CheckOut",
                fake_checkout,
                today
            ))

        # Açık kayıtları kapat
        # Normal günde de, resmî tatilde de giriş yapan kişi incelemeye düşer
        cursor.execute("""
            UPDATE AttendanceLogs
            SET LastCheckOut = ?,
                NeedHRReview = 1
            WHERE WorkDate = ?
              AND FirstCheckIn IS NOT NULL
              AND LastCheckOut IS NULL
        """, (
            fake_checkout,
            today
        ))

        updated_count = cursor.rowcount

        # Resmî tatilde giriş-çıkışını tamamlamış olanları da incelemeye al
        if is_official_holiday:
            cursor.execute("""
                UPDATE AttendanceLogs
                SET NeedHRReview = 1
                WHERE WorkDate = ?
                  AND FirstCheckIn IS NOT NULL
            """, (today,))

            holiday_review_count = cursor.rowcount
        else:
            holiday_review_count = 0

        conn.commit()

        if is_official_holiday:
            print(
                f"📅 RESMÎ TATİL: {holiday[0]} - "
                f"{holiday_review_count} çalışan İK incelemesine alındı. "
                f"{updated_count} açık kayıt otomatik kapatıldı."
            )
        else:
            print(
                f"🔥 AUTO CHECKOUT ÇALIŞTI - "
                f"{updated_count} kayıt güncellendi."
            )

    except Exception as e:
        conn.rollback()
        print(f"❌ AUTO CHECKOUT HATASI: {e}")

    finally:
        conn.close()

@app.on_event("startup")
def start_scheduler():
    scheduler.start()

scheduler.add_job(
    close_unfinished_attendances,
    trigger="cron",
    hour=23,
    minute=59,
)

def calculate_monthly_puantaj(
    cursor,
    user_id: int,
    year: int,
    month: int,
    daily_hours: float = 7.5
):
    month_day_count = calendar.monthrange(year, month)[1]
    today = date.today()

    normal_days = 0.0
    weekly_off_days = 0.0
    official_holiday_days = 0.0
    worked_holiday_days = 0.0

    worked_holiday_hours = 0.0
    missing_normal_days = 0.0

    details = []

    for day_number in range(1, month_day_count + 1):
        current_date = date(year, month, day_number)

        # O gün resmî tatil mi?
        holiday = get_official_holiday(
            cursor,
            current_date
        )

        # Personelin o günkü kaydı
        cursor.execute("""
            SELECT
                FirstCheckIn,
                LastCheckOut,
                NeedHRReview
            FROM AttendanceLogs
            WHERE UserId = ?
              AND WorkDate = ?
        """, (
            user_id,
            current_date
        ))

        attendance = cursor.fetchone()

        first_check_in = None
        last_check_out = None
        need_hr_review = 0

        if attendance:
            first_check_in = attendance[0]
            last_check_out = attendance[1]
            need_hr_review = attendance[2] or 0

        worked = first_check_in is not None
        worked_hours = 0.0

        if (
            first_check_in is not None
            and last_check_out is not None
        ):
            worked_seconds = (
                last_check_out - first_check_in
            ).total_seconds()

            worked_hours = max(
                worked_seconds / 3600,
                0
            )

        # ----------------------------------
        # 1. Resmî tatil
        # ----------------------------------
        if holiday:
            day_rate = holiday["day_rate"]

            official_holiday_days += day_rate

            if worked:
                worked_holiday_days += day_rate
                worked_holiday_hours += worked_hours
                status = "Çalışılan Resmî Tatil"
            else:
                status = "Resmî Tatil"

            details.append({
                "date": current_date.isoformat(),
                "day_type": status,
                "holiday_name": holiday["holiday_name"],
                "day_rate": day_rate,
                "worked": worked,
                "worked_hours": round(worked_hours, 2),
                "need_hr_review": bool(need_hr_review)
            })

            continue

        # ----------------------------------
        # 2. Hafta tatili
        # Sadece Pazar
        # ----------------------------------
        if current_date.weekday() == 6:
            weekly_off_days += 1

            details.append({
                "date": current_date.isoformat(),
                "day_type": "Hafta Tatili",
                "holiday_name": None,
                "day_rate": 1.0,
                "worked": worked,
                "worked_hours": round(worked_hours, 2),
                "need_hr_review": bool(need_hr_review)
            })

            continue

        # ----------------------------------
        # 3. Normal takvim günü
        # Cumartesi de buraya girer
        # ----------------------------------
        normal_days += 1

        if worked:
            status = "Normal Çalışma"

        elif current_date > today:
            status = "Gelecek Normal Gün"

        elif current_date == today:
            status = "Bugün - Henüz Giriş Yok"

        else:
            missing_normal_days += 1
            status = "Giriş Kaydı Bulunmayan Normal Gün"

        details.append({
            "date": current_date.isoformat(),
            "day_type": status,
            "holiday_name": None,
            "day_rate": 1.0,
            "worked": worked,
            "worked_hours": round(worked_hours, 2),
            "need_hr_review": bool(need_hr_review)
        })

    # J-HR örneğindeki mantık:
    # gün sayısı × günlük çalışma saati
    normal_hours = normal_days * daily_hours
    weekly_off_hours = weekly_off_days * daily_hours
    official_holiday_hours = (
        official_holiday_days * daily_hours
    )

    # Şimdilik ücretsiz izin/devamsızlık kesintisi yok
    unpaid_leave_days = 0.0

    ssk_days = month_day_count - unpaid_leave_days
    tax_days = month_day_count - unpaid_leave_days
    total_days = month_day_count - unpaid_leave_days

    return {
        "year": year,
        "month": month,
        "month_day_count": month_day_count,

        "ssk_days": round(ssk_days, 2),
        "tax_days": round(tax_days, 2),
        "total_days": round(total_days, 2),

        "normal_days": round(normal_days, 2),
        "normal_hours": round(normal_hours, 2),

        "weekly_off_days": round(weekly_off_days, 2),
        "weekly_off_hours": round(weekly_off_hours, 2),

        "official_holiday_days": round(
            official_holiday_days,
            2
        ),
        "official_holiday_hours": round(
            official_holiday_hours,
            2
        ),

        "worked_holiday_days": round(
            worked_holiday_days,
            2
        ),
        "worked_holiday_hours": round(
            worked_holiday_hours,
            2
        ),

        "missing_normal_days": round(
            missing_normal_days,
            2
        ),

        "details": details
    }
def format_number(value):
    value = float(value)

    if value.is_integer():
        return str(int(value))

    return f"{value:.2f}".rstrip("0").rstrip(".")

def add_pnt_line(card, nr, day, hour):
    if day <= 0:
        return

    line = ET.SubElement(card, "PNTLINE")

    ET.SubElement(line, "Typ").text = "1"
    ET.SubElement(line, "Nr").text = str(nr)
    ET.SubElement(line, "Lnday").text = format_number(day)
    ET.SubElement(line, "Lnhour").text = format_number(hour)

   
def prettify_xml(root):

      xml_content = ET.tostring(
        root,
        encoding="utf-8"
    )

      parsed_xml = minidom.parseString(xml_content)

      return parsed_xml.toprettyxml(
        indent="  ",
        encoding="utf-8"
    )

# QR oluşturma isteği modeli
class QRRequest(BaseModel):
    tckn: str
    device_id: str

# Login modeli kullanıcı giriş
class LoginRequest(BaseModel):
    tckn: str
    password: str

class UserCreate(BaseModel):
    admin_id: int
    tckn: str
    ad: str
    soyad: str
    password: str
    device_id: str
    department_id: int
    branch_id: int

class VerifyQRRequest(BaseModel):
    token: str
    branch_id: int

class AttendanceUpdate(BaseModel):
    firstCheckIn: datetime
    lastCheckOut: datetime
    editedBy: int

class HRUpdateRequest(BaseModel):
    id: int
    checkIn: str
    checkOut: str
    editedBy:int

def get_official_holiday(cursor, work_date):
    cursor.execute("""
        SELECT HolidayName, DayRate
        FROM OfficialHolidays
        WHERE HolidayDate = ?
    """, (work_date,))

    row = cursor.fetchone()

    if row is None:
        return None

    return {
        "holiday_name": row[0],
        "day_rate": float(row[1])
    }

def get_official_holiday(cursor, current_date):
    cursor.execute("""
        SELECT
            HolidayName,
            DayRate
        FROM OfficialHolidays
        WHERE HolidayDate = ?
    """, (current_date,))

    row = cursor.fetchone()

    if row is None:
        return None

    return {
        "holiday_name": row[0],
        "day_rate": float(row[1])
    }

@app.post("/generate-qr")
def generate_qr(data: QRRequest):

    conn = get_connection()
    cursor = conn.cursor()

    # Kullanıcıyı bul
    cursor.execute(
        "SELECT Id FROM Users WHERE TCKimlikNo=?",
        (data.tckn,)
    )

    user = cursor.fetchone()

    if not user:
        return {
            "status": "error",
            "message": "Kullanıcı bulunamadı"
        }

    # Token oluştur
    token = str(uuid.uuid4())

    created_at = datetime.now()
    expires_at = created_at + timedelta(seconds=15)

    # SQL'e kaydet
    cursor.execute("""
        INSERT INTO QRTokens
        (UserId, DeviceId, Token, CreatedAt, ExpiresAt, IsUsed)
        VALUES (?, ?, ?, ?, ?, ?)
    """,
    (
        user[0],
        data.device_id,
        token,
        created_at,
        expires_at,
        False
    ))

    conn.commit()

    return {
        "status": "success",
        "token": token,
        "expires_in": 15
    }

# Ana sayfa
@app.get("/")
def home():
    return {"message": "PDKS backend çalışıyor"}

# Login endpoint
@app.post("/login")
def login(data: LoginRequest):

    conn = get_connection()
    cursor = conn.cursor()

    cursor.execute("""
        SELECT
            Id,
            Ad,
            Soyad,
            Role
        FROM Users
        WHERE TCKimlikNo = ?
        AND Password = ?
        AND Aktif = 1
    """,
    (
        data.tckn,
        data.password
    ))

    user = cursor.fetchone()

    conn.close()

    if not user:
        return {
            "status": "error",
            "message": "Hatalı giriş"
        }

    return {
    "status": "success",
    "user_id": user[0],
    "tckn": data.tckn,
    "name": f"{user[1]} {user[2]}",
    "role": user[3]
}

@app.post("/create-user")
def create_user(data: UserCreate):

    conn = get_connection()
    cursor = conn.cursor()

    # Admin kontrolü
    cursor.execute(
        "SELECT Role FROM Users WHERE Id = ?",
        (data.admin_id,)
    )

    admin = cursor.fetchone()

    if not admin or admin[0] != "admin":
        conn.close()

        return {
            "status": "error",
            "message": "Bu işlem için admin yetkisi gerekiyor"
        }

    # Kullanıcı ekle
    cursor.execute("""
        INSERT INTO Users
        (
            TCKimlikNo,
            Ad,
            Soyad,
            Password,
            DeviceId,
            Aktif,
            DepartmentId,
            BranchId,
            CreatedAt
        )
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    """,
    (
        data.tckn,
        data.ad,
        data.soyad,
        data.password,
        data.device_id,
        1,
        data.department_id,
        data.branch_id,
        datetime.now()
    ))

    conn.commit()
    conn.close()

    return {
        "status": "success",
        "message": "Kullanıcı oluşturuldu"
    }

@app.post("/verify-qr")
def verify_qr(data: VerifyQRRequest):

    conn = get_connection()
    cursor = conn.cursor()

    now = datetime.now()
    today = now.date()

    # 1. QR doğrulama
    cursor.execute("""
        SELECT UserId, DeviceId, ExpiresAt, IsUsed
        FROM QRTokens
        WHERE Token = ?
    """, (data.token,))

    qr = cursor.fetchone()

    if not qr:
        conn.close()
        return {"status": "error", "message": "QR bulunamadı"}

    user_id, qr_device_id, expires_at, is_used = qr

    if is_used:
        conn.close()
        return {"status": "error", "message": "QR daha önce kullanılmış"}

    if now > expires_at:
        conn.close()
        return {"status": "error", "message": "QR süresi dolmuş"}
    
    # 2. Cihaz kontrolü
    cursor.execute("""
        SELECT DeviceId
        FROM Users
        WHERE Id = ?
    """, (user_id,))

    user = cursor.fetchone()

    if not user:
        conn.close()
        return {"status": "error", "message": "Kullanıcı bulunamadı"}

    registered_device_id = user[0]

    # İlk kez QR okutuyorsa cihazı kaydet
    if registered_device_id is None:
        cursor.execute("""
            UPDATE Users
            SET DeviceId = ?
            WHERE Id = ?
        """, (qr_device_id, user_id))

        conn.commit()

    # Daha önce kayıtlı cihaz varsa aynı mı kontrol et
    elif registered_device_id != qr_device_id:
        conn.close()
        return {
            "status": "error",
            "message": "Bu kullanıcı sadece kendi kayıtlı telefonundan QR okutabilir."
        }

    branch_id = data.branch_id

    # 3. Son hareketi bul
    cursor.execute("""
        SELECT TOP 1 MovementType
        FROM AttendanceMovements
        WHERE UserId = ?
        AND WorkDate = ?
        ORDER BY MovementTime DESC
    """, (user_id, today))

    last = cursor.fetchone()

    # 4. CheckIn / CheckOut karar
    if not last:
        movement_type = "CheckIn"

    elif last[0] == "CheckIn":
        movement_type = "CheckOut"

    else:
        movement_type = "CheckIn"

    # 5. Movement kaydı
    cursor.execute("""
        INSERT INTO AttendanceMovements
        (UserId, BranchId, MovementType, MovementTime, WorkDate)
        VALUES (?, ?, ?, ?, ?)
    """, (
        user_id,
        branch_id,
        movement_type,
        now,
        today
    ))

    # 6. AttendanceLogs kontrol
    cursor.execute("""
        SELECT FirstCheckIn, LastCheckOut
        FROM AttendanceLogs
        WHERE UserId = ?
        AND WorkDate = ?
    """, (user_id, today))

    log = cursor.fetchone()

    if not log:
        first = now if movement_type == "CheckIn" else None
        last_out = now if movement_type == "CheckOut" else None

        cursor.execute("""
            INSERT INTO AttendanceLogs
            (UserId, WorkDate, FirstCheckIn, LastCheckOut,
             CheckInBranchId, CheckOutBranchId, NeedHRReview)
            VALUES (?, ?, ?, ?, ?, ?, ?)
        """, (
            user_id,
            today,
            first,
            last_out,
            branch_id if movement_type == "CheckIn" else None,
            branch_id if movement_type == "CheckOut" else None,
            0
        ))

    else:
        first, last_out = log

        if movement_type == "CheckIn" :  
            if first is None:
                first = now

            last_out=None

            check_in_branch_id = branch_id
            check_out_branch_id = None

        elif movement_type == "CheckOut":
            last_out = now

            check_in_branch_id = None
            check_out_branch_id = branch_id

        need_hr = False

        if first and last_out:
            worked=last_out-first
            if worked.total_seconds() < 9*3600:
                need_hr=True


        cursor.execute("""
            UPDATE AttendanceLogs
            SET FirstCheckIn = ?,
                LastCheckOut = ?,
                CheckInBranchId = COALESCE(CheckInBranchId, ?),
                CheckOutBranchId = ?,
                NeedHRReview = ?
            WHERE UserId = ? AND WorkDate = ?
        """, (
            first,
            last_out,
            branch_id if movement_type == "CheckIn" else None,
            branch_id if movement_type == "CheckOut" else None,
            1 if need_hr else 0,
            user_id,
            today
        ))

    # 7. QR kullanıldı
    cursor.execute("""
        UPDATE QRTokens
        SET IsUsed = 1
        WHERE Token = ?
    """, (data.token,))

    conn.commit()
    conn.close()

    return {
        "status": "success",
        "movement": movement_type
    }
    
@app.post("/run-hr-check")
def run_hr_check():

    close_unfinished_attendances()

    return {
        "status": "success",
        "message": "İK kontrolü tamamlandı"
    }

@app.get("/daily-report/{user_id}")
def daily_report(user_id: int, report_date: str):

    conn = get_connection()
    cursor = conn.cursor()

    # o güne ait tüm hareketleri çek
    cursor.execute("""
        SELECT MovementType, MovementTime, BranchId
        FROM AttendanceMovements
        WHERE UserId = ?
        AND WorkDate = ?
        ORDER BY MovementTime ASC
    """, (user_id, report_date))

    rows = cursor.fetchall()

    conn.close()

    if not rows:
        return {
            "status": "error",
            "message": "Kayıt bulunamadı"
        }

    # giriş-çıkışları topla
    total_minutes = 0
    last_in = None
    movement_count = len(rows)

    for r in rows:

        m_type = r[0]
        m_time = r[1]

        if m_type == "IN":
            last_in = m_time

        elif m_type == "OUT" and last_in:
            diff = (m_time - last_in).total_seconds() / 60
            total_minutes += diff
            last_in = None

    return {
        "status": "success",
        "user_id": user_id,
        "date": report_date,
        "worked_hours": round(total_minutes / 60, 2),
        "movement_count": movement_count
    }

@app.get("/range-report/{user_id}")
def range_report(user_id: int, start_date: str, end_date: str):

    conn = get_connection()
    cursor = conn.cursor()

    # tarih parse
    start_date = datetime.strptime(start_date, "%Y-%m-%d").date()
    end_date = datetime.strptime(end_date, "%Y-%m-%d").date()

    # veriyi çek
    cursor.execute("""
        SELECT WorkDate, MovementType, MovementTime
        FROM AttendanceMovements
        WHERE UserId = ?
        AND WorkDate BETWEEN ? AND ?
        ORDER BY WorkDate, MovementTime
    """, (user_id, start_date, end_date))

    rows = cursor.fetchall()
    conn.close()

    if not rows:
        return {
            "status": "error",
            "message": "Kayıt bulunamadı"
        }

    # hesaplama
    daily = {}
    total_minutes = 0

    for r in rows:

        work_date = r[0]
        m_type = r[1]
        m_time = r[2]

        if work_date not in daily:
            daily[work_date] = {
                "last_in": None,
                "minutes": 0
            }

        if m_type == "IN":
            daily[work_date]["last_in"] = m_time

        elif m_type == "OUT" and daily[work_date]["last_in"]:
            diff = (m_time - daily[work_date]["last_in"]).total_seconds() / 60
            daily[work_date]["minutes"] += diff
            total_minutes += diff
            daily[work_date]["last_in"] = None

    # response hazırla
    daily_list = []

    for k, v in daily.items():
        daily_list.append({
            "date": str(k),
            "worked_hours": round(v["minutes"] / 60, 2)
        })

    return {
        "status": "success",
        "user_id": user_id,
        "start_date": str(start_date),
        "end_date": str(end_date),
        "total_hours": round(total_minutes / 60, 2),
        "daily_breakdown": daily_list
    }

@app.get("/monthly-report/{user_id}")
def monthly_report(user_id: int, month: int, year: int):

    # ayın başlangıcı
    start_date = datetime(year, month, 1)

    # bir sonraki ayın ilk günü (bitiş için)
    if month == 12:
        end_date = datetime(year + 1, 1, 1)
    else:
        end_date = datetime(year, month + 1, 1)

    # range formatına çevir
    start_str = start_date.strftime("%Y-%m-%d")
    end_str = end_date.strftime("%Y-%m-%d")

    # direkt range-report çağır
    return range_report(user_id, start_str, end_str)

@app.get("/history/{tckn}")
def get_history(tckn: str):
    conn = get_connection()
    cursor = conn.cursor()

    cursor.execute(
        "SELECT Id FROM Users WHERE TCKimlikNo = ?",
        (tckn,)
    )

    user = cursor.fetchone()

    if not user:
        return {
            "status": "error",
            "message": "Kullanıcı bulunamadı"
        }

    user_id = user[0]

    cursor.execute("""
        SELECT TOP 20
            WorkDate,
            FirstCheckIn,
            LastCheckOut,
            NeedHRReview
        FROM AttendanceLogs
        WHERE UserId = ?
        ORDER BY WorkDate DESC
    """, (user_id,))

    rows = cursor.fetchall()

    history = []

    for row in rows:
        work_date = row[0]
        first_check_in = row[1]
        last_check_out = row[2]
        need_hr_review = bool(row[3])

        check_in_text = first_check_in.strftime("%H:%M") if first_check_in else "--"
        check_out_text = last_check_out.strftime("%H:%M") if last_check_out else "--"

        if first_check_in and last_check_out:
            duration = last_check_out - first_check_in
            total_minutes = int(duration.total_seconds() // 60)
            hours = total_minutes // 60
            minutes = total_minutes % 60
            worked_time = f"{hours} Saat {minutes} Dakika"
        else:
            worked_time = "Tamamlanmadı"

        history.append({
            "work_date": work_date.strftime("%d.%m.%Y"),
            "check_in": check_in_text,
            "check_out": check_out_text,
            "worked_time": worked_time,
            "need_hr_review": need_hr_review
        })

    return {
        "status": "success",
        "history": history
    }

@app.get("/movements/{tckn}")
def get_movements(tckn: str):
    conn = get_connection()
    cursor = conn.cursor()

    cursor.execute(
        "SELECT Id FROM Users WHERE TCKimlikNo = ?",
        (tckn,)
    )

    user = cursor.fetchone()

    if not user:
        return {
            "status": "error",
            "message": "Kullanıcı bulunamadı"
        }

    user_id = user[0]
    today = date.today()

    cursor.execute("""
        SELECT MovementTime, MovementType
        FROM AttendanceMovements
        WHERE UserId = ? AND WorkDate = ?
        ORDER BY MovementTime ASC
    """, (user_id, today))

    rows = cursor.fetchall()

    movements = []

    for row in rows:
        movements.append({
            "time": row[0].strftime("%H:%M"),
            "type": row[1]
        })

    return {
        "status": "success",
        "movements": movements
    }

@app.get("/hr/reviews")
def get_hr_reviews():
    conn = get_connection()
    cursor = conn.cursor()

    cursor.execute("""
        SELECT
            A.Id,
            U.Ad,
            U.Soyad,
            A.WorkDate,
            A.FirstCheckIn,
            A.LastCheckOut
        FROM AttendanceLogs A
        INNER JOIN Users U ON A.UserId = U.Id
        WHERE A.NeedHRReview = 1
        ORDER BY A.WorkDate DESC
    """)

    rows = cursor.fetchall()
    conn.close()

    records = []

    for row in rows:
        records.append({
            "id": row[0],
            "name": f"{row[1]} {row[2]}",
            "date": str(row[3]),
            "checkIn": row[4].strftime("%H:%M") if row[4] else "-",
            "checkOut": row[5].strftime("%H:%M") if row[5] else "-",
        })

    return {
        "status": "success",
        "records": records
    }

@app.post("/hr/update-review")
def update_hr_review(data: HRUpdateRequest):
    conn = get_connection()
    cursor = conn.cursor()

    # Eski giriş/çıkış değerlerini al
    cursor.execute("""
        SELECT FirstCheckIn, LastCheckOut, WorkDate
        FROM AttendanceLogs
        WHERE Id = ?
    """, (data.id,))

    old_record = cursor.fetchone()

    if not old_record:
        conn.close()
        return {
            "status": "error",
            "message": "Kayıt bulunamadı"
        }

    old_check_in = old_record[0]
    old_check_out = old_record[1]
    work_date = old_record[2]

    # Yeni saatleri datetime'a çevir
    new_check_in = datetime.combine(
        work_date,
        datetime.strptime(data.checkIn, "%H:%M").time()
    )

    new_check_out = datetime.combine(
        work_date,
        datetime.strptime(data.checkOut, "%H:%M").time()
    )

    # AttendanceLogs güncelle
    cursor.execute("""
        UPDATE AttendanceLogs
        SET
            FirstCheckIn = ?,
            LastCheckOut = ?,
            NeedHRReview = 0
        WHERE Id = ?
    """, (
        new_check_in,
        new_check_out,
        data.id
    ))

    # Değişiklik geçmişine kaydet
    cursor.execute("""
    INSERT INTO AttendanceEditLogs
    (
        AttendanceId,
        OldFirstCheckIn,
        NewFirstCheckIn,
        OldLastCheckOut,
        NewLastCheckOut,
        EditedAt,
        EditedBy
    )
    VALUES (?, ?, ?, ?, ?, ?, ?)
""", (
    data.id,
    old_check_in,
    new_check_in,
    old_check_out,
    new_check_out,
    datetime.now(),
    data.editedBy
))

    conn.commit()
    conn.close()

    return {
        "status": "success",
        "message": "Kayıt güncellendi"
    }

@app.get("/dashboard/{tckn}")
def dashboard(tckn: str):
    conn = get_connection()
    cursor = conn.cursor()

    today = datetime.now().date()

    cursor.execute("""
        SELECT Id
        FROM Users
        WHERE TCKimlikNo = ?
    """, (tckn,))

    user = cursor.fetchone()

    if not user:
        conn.close()
        return {
            "status": "error",
            "message": "Kullanıcı bulunamadı"
        }

    user_id = user[0]

    cursor.execute("""
        SELECT FirstCheckIn, LastCheckOut, NeedHRReview
        FROM AttendanceLogs
        WHERE UserId = ?
        AND WorkDate = ?
    """, (user_id, today))

    row = cursor.fetchone()
    conn.close()

    if not row:
        return {
            "status": "success",
            "check_in": "--",
            "check_out": "--",
            "worked_time": "0 Saat 0 Dakika",
            "status_text": "Henüz giriş yapılmadı",
            "need_hr_review": False
        }

    first_checkin = row[0]
    last_checkout = row[1]
    need_review = row[2]

    check_in_text = first_checkin.strftime("%H:%M") if first_checkin else "--"
    check_out_text = last_checkout.strftime("%H:%M") if last_checkout else "--"

    if first_checkin and last_checkout:
        diff = last_checkout - first_checkin

    elif first_checkin and not last_checkout:
        diff = datetime.now() - first_checkin

    else:
        diff = None

    if diff:
        total_minutes = int(diff.total_seconds() / 60)
        hours = total_minutes // 60
        minutes = total_minutes % 60
        worked_time = f"{hours} Saat {minutes} Dakika"
    else:
        worked_time = "0 Saat 0 Dakika"

    if first_checkin and not last_checkout:
        status_text = "Çalışıyor"
    elif first_checkin and last_checkout:
        status_text = "Çıkış yapıldı"
    else:
        status_text = "Henüz giriş yapılmadı"

    return {
        "status": "success",
        "check_in": check_in_text,
        "check_out": check_out_text,
        "worked_time": worked_time,
        "status_text": status_text,
        "need_hr_review": bool(need_review)
    }

@app.get("/official-holidays")
def get_official_holidays(year: int):
    conn = get_connection()
    cursor = conn.cursor()

    try:
        cursor.execute("""
            SELECT
                Id,
                HolidayDate,
                HolidayName,
                DayRate
            FROM OfficialHolidays
            WHERE YEAR(HolidayDate) = ?
            ORDER BY HolidayDate
        """, (year,))

        holidays = []

        for row in cursor.fetchall():
            holidays.append({
                "id": row[0],
                "holiday_date": row[1].isoformat(),
                "holiday_name": row[2],
                "day_rate": float(row[3])
            })

        return {
            "status": "success",
            "holidays": holidays
        }

    except Exception as e:
        return {
            "status": "error",
            "message": str(e)
        }

    finally:
        conn.close()


@app.get("/monthly-puantaj/{user_id}")
def get_monthly_puantaj(
    user_id: int,
    year: int,
    month: int
):
    if month < 1 or month > 12:
        return {
            "status": "error",
            "message": "Ay değeri 1 ile 12 arasında olmalıdır"
        }

    conn = get_connection()
    cursor = conn.cursor()

    try:
        cursor.execute("""
            SELECT
                Id,
                TCKimlikNo,
                Ad,
                Soyad,
                PersonCode
            FROM Users
            WHERE Id = ?
              AND Aktif = 1
        """, (user_id,))

        user = cursor.fetchone()

        if user is None:
            return {
                "status": "error",
                "message": "Aktif kullanıcı bulunamadı"
            }

        calculation = calculate_monthly_puantaj(
            cursor=cursor,
            user_id=user_id,
            year=year,
            month=month,
            daily_hours=7.5
        )

        return {
            "status": "success",
            "employee": {
                "id": user[0],
                "tckn": user[1],
                "name": user[2],
                "surname": user[3],
                "person_code": user[4]
            },
            "puantaj": calculation
        }

    except Exception as e:
        return {
            "status": "error",
            "message": str(e)
        }

    finally:
        conn.close()       


@app.get("/export-puantaj-xml")
def export_puantaj_xml(year: int, month: int):

    if month < 1 or month > 12:
        return {
            "status": "error",
            "message": "Ay değeri 1 ile 12 arasında olmalıdır"
        }

    conn = get_connection()
    cursor = conn.cursor()

    try:
        cursor.execute("""
            SELECT
                Id,
                PersonCode,
                Ad,
                Soyad
            FROM Users
            WHERE Aktif = 1
            ORDER BY PersonCode
        """)

        users = cursor.fetchall()

        root = ET.Element("PNTCARDS")

        for user in users:

            user_id = user[0]
            person_code = user[1]
            name = user[2]
            surname = user[3]

            # J-HR aktarımı için PersonCode zorunlu
            if person_code is None or str(person_code).strip() == "":
                continue

            report = calculate_monthly_puantaj(
                cursor=cursor,
                user_id=user_id,
                year=year,
                month=month,
                daily_hours=7.5
            )

            card = ET.SubElement(root, "PNTCARD")

            ET.SubElement(card, "PersonCode").text = str(person_code)
            ET.SubElement(card, "Name").text = str(name or "")
            ET.SubElement(card, "SurName").text = str(surname or "")

            ET.SubElement(card, "SSKDays").text = format_number(
                report["ssk_days"]
            )

            ET.SubElement(card, "TaxDays").text = format_number(
                report["tax_days"]
            )

            ET.SubElement(card, "TotDays").text = format_number(
                report["total_days"]
            )

            # Dokümandaki döneme ait sıra numarası
            ET.SubElement(card, "PeriodNr").text = str(month)

            ET.SubElement(card, "ResDevSGKDay").text = "0"
            ET.SubElement(card, "ResDevTaxDay").text = "0"

            # Typ 1 - Mesailer
            # Nr 1 - Normal
            add_pnt_line(
                card=card,
                nr=1,
                day=report["normal_days"],
                hour=report["normal_hours"]
            )

            # Nr 2 - Hafta Tatili
            add_pnt_line(
                card=card,
                nr=2,
                day=report["weekly_off_days"],
                hour=report["weekly_off_hours"]
            )

            # Nr 3 - Resmî Tatil
            add_pnt_line(
                card=card,
                nr=3,
                day=report["official_holiday_days"],
                hour=report["official_holiday_hours"]
            )

            # Nr 5 - Çalışılan Tatil
            add_pnt_line(
                card=card,
                nr=5,
                day=report["worked_holiday_days"],
                hour=report["worked_holiday_hours"]
            )

        xml_content = prettify_xml(root)

        filename = f"PDKS_{year}_{month:02d}.xml"

        return Response(
            content=xml_content,
            media_type="application/xml",
            headers={
                "Content-Disposition":
                    f'attachment; filename="{filename}"'
            }
        )

    except Exception as e:
        return {
            "status": "error",
            "message": str(e)
        }

    finally:
        conn.close()