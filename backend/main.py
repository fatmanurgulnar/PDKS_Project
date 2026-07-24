import calendar
import uuid
import xml.etree.ElementTree as ET

from datetime import date, datetime, time, timedelta
from typing import Optional
from xml.dom import minidom

from apscheduler.schedulers.background import BackgroundScheduler
from fastapi import Body, FastAPI, HTTPException, Query, Response
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel

from database import get_connection

app = FastAPI()

app.mount(
    "/uploads",
    StaticFiles(directory="uploads"),
    name="uploads"
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)
scheduler = BackgroundScheduler()

def close_unfinished_attendances():
    conn = get_connection()
    cursor = conn.cursor()

    try:
        today = datetime.now().date()

        fake_checkout = datetime.combine(
            today,
            time(23, 59, 59)
        )

        # Açık kalan giriş kayıtlarını bul
        cursor.execute("""
            SELECT
                Id,
                UserId
            FROM AttendanceLogs
            WHERE WorkDate = ?
              AND FirstCheckIn IS NOT NULL
              AND LastCheckOut IS NULL
        """, (today,))

        open_records = cursor.fetchall()

        updated_count = 0

        for record in open_records:
            attendance_id = record[0]
            user_id = record[1]

            # Kullanıcının son hareketindeki şubeyi bul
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

            branch_id = (
                last_movement[0]
                if last_movement
                else None
            )

            # Otomatik çıkış hareketi oluştur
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

            # AttendanceLogs kaydını kapat
            cursor.execute("""
                UPDATE AttendanceLogs
                SET
                    LastCheckOut = ?,
                    CheckOutBranchId = ?,
                    NeedHRReview = 1,
                    ReviewReason = ?
                WHERE Id = ?
            """, (
                fake_checkout,
                branch_id,
                "Giriş yapıldı ancak gün içinde çıkış yapılmadı. "
                "Sistem tarafından otomatik çıkış oluşturuldu.",
                attendance_id
            ))

            updated_count += 1

        conn.commit()
        return updated_count

        print(
            f"🔥 AUTO CHECKOUT ÇALIŞTI - "
            f"{updated_count} açık kayıt kapatıldı."
        )

    except Exception as e:
        conn.rollback()
        print(f"❌ AUTO CHECKOUT HATASI: {e}")

    finally:
        conn.close()


@app.on_event("startup")
def start_scheduler():
    scheduler.start()

def run_daily_schedule_review():
    conn = get_connection()
    cursor = conn.cursor()

    try:
        today = date.today()

        weekday_columns = [
            "Monday",
            "Tuesday",
            "Wednesday",
            "Thursday",
            "Friday",
            "Saturday",
            "Sunday",
        ]

        weekday_column = weekday_columns[today.weekday()]

        # Giriş yapmayan çalışanları doğrudan İK incelemesine ekle
        insert_query = f"""
            INSERT INTO AttendanceLogs (
                UserId,
                WorkDate,
                FirstCheckIn,
                LastCheckOut,
                NeedHRReview
            )
            SELECT
                U.Id,
                ?,
                NULL,
                NULL,
                1
            FROM Users U

            OUTER APPLY (
                SELECT TOP 1
                    EWS.IsWorkingDay
                FROM EmployeeWorkSchedules EWS
                WHERE EWS.UserId = U.Id
                  AND ? BETWEEN EWS.StartDate AND EWS.EndDate
                  AND EWS.IsActive = 1
                ORDER BY EWS.Id DESC
            ) TemporarySchedule

            OUTER APPLY (
                SELECT TOP 1
                    EDS.{weekday_column} AS IsWorkingDay
                FROM EmployeeDefaultSchedules EDS
                WHERE EDS.UserId = U.Id
                  AND EDS.IsActive = 1
                ORDER BY EDS.Id DESC
            ) DefaultSchedule

            WHERE U.Aktif = 1

              AND (
                    U.Role IS NULL
                    OR LOWER(LTRIM(RTRIM(U.Role))) NOT IN (
                        'admin',
                        'hr',
                        'branchmanager'
                    )
              )

              AND CASE
                    WHEN TemporarySchedule.IsWorkingDay IS NOT NULL
                        THEN TemporarySchedule.IsWorkingDay
                    ELSE ISNULL(DefaultSchedule.IsWorkingDay, 0)
                  END = 1

              AND NOT EXISTS (
                    SELECT 1
                    FROM AttendanceLogs AL
                    WHERE AL.UserId = U.Id
                      AND AL.WorkDate = ?
              )
        """

        cursor.execute(
            insert_query,
            (
                today,
                today,
                today,
            ),
        )

        inserted_count = cursor.rowcount

        # Bugünkü mevcut kayıtları al
        cursor.execute(
            """
            SELECT
                Id,
                UserId
            FROM AttendanceLogs
            WHERE WorkDate = ?
            """,
            (today,),
        )

        attendances = cursor.fetchall()

        # Giriş/çıkış yapan çalışanları çalışma planına göre değerlendir
        for attendance in attendances:
            attendance_id = attendance[0]
            user_id = attendance[1]

            cursor.execute(
                """
                SELECT
                    FirstCheckIn,
                    LastCheckOut
                FROM AttendanceLogs
                WHERE Id = ?
                """,
                (attendance_id,),
            )

            attendance_times = cursor.fetchone()

            if not attendance_times:
                continue

            first_check_in = attendance_times[0]
            last_check_out = attendance_times[1]

            # Hiç giriş yapmayan zaten NeedHRReview = 1 olarak eklendi
            if first_check_in is None and last_check_out is None:
                continue

            check_attendance_against_schedule(
                cursor=cursor,
                user_id=user_id,
                work_date=today,
                attendance_id=attendance_id,
                tolerance_minutes=15,
            )

        conn.commit()

        print(
            f"✅ Günlük kontrol tamamlandı. "
            f"{inserted_count} giriş yapmayan çalışan eklendi."
        )

        return inserted_count

    except Exception as e:
        conn.rollback()
        print(
            "❌ Günlük çalışma planı kontrol hatası:",
            repr(e),
        )
        raise

    finally:
        conn.close()

scheduler.add_job(
    run_daily_schedule_review,
    trigger="cron",
    hour=23,
    minute=58,
    id="daily_schedule_review",
    replace_existing=True,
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
    department_id: int
    branch_id: int
    role:str="Personel"
    person_code:str

class UpdateEmployeeRequest(BaseModel):
    employee_id: int
    ad: str
    soyad: str
    tckn: str
    person_code: str
    department_id: int
    branch_id: int
    role: str
    aktif: bool
    password: Optional[str] = None
    device_id: Optional[str] = None

class VerifyQRRequest(BaseModel):
    token: str
    device_name: str

class AttendanceUpdate(BaseModel):
    firstCheckIn: datetime
    lastCheckOut: datetime
    editedBy: int

class HRUpdateRequest(BaseModel):
    id: int
    checkIn: str
    checkOut: str
    editedBy:int

class EmployeeUpdateRequest(BaseModel):
    ad: str
    soyad: str
    department_id: int
    branch_id: int
    role: str
    person_code: str

class HolidayRequest(BaseModel):
    holiday_date: date
    holiday_name: str
    is_half_day: bool = False

class ScheduleCreateRequest(BaseModel):
    user_id: int
    role: str | None = None
    employee_ids: list[int]
    start_date: date
    end_date: date
    start_time: time
    end_time: time
    break_minutes: int = 0
    description: str | None = None

class UpdateAssignedScheduleRequest(BaseModel):
    user_id: int
    start_date: str
    end_date: str
    start_time: str
    end_time: str
    break_minutes: int
    description: str | None = None
    is_active: bool = True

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
    expires_at = created_at + timedelta(seconds=15)  # 10 dakika geçerlilik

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
            Role,
            BranchId       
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
    "role": user[3],
    "branch_id": user[4]
}

@app.get("/schedule/employees")
def get_schedule_employees(
    user_id: int,
    branch_id: int | None = None
):
    conn = get_connection()
    cursor = conn.cursor()

    try:
        # İşlem yapan kullanıcının rolünü ve şubesini al
        cursor.execute(
            """
            SELECT
                Role,
                BranchId
            FROM Users
            WHERE Id = ?
              AND Aktif = 1
            """,
            (user_id,)
        )

        current_user = cursor.fetchone()

        if not current_user:
            return {
                "status": "error",
                "message": "Kullanıcı bulunamadı."
            }

        role = str(current_user[0] or "").strip().lower()
        current_branch_id = current_user[1]

        query = """
            SELECT
                U.Id,
                U.Ad,
                U.Soyad,
                U.PersonCode,
                U.DepartmentId,
                D.DepartmentName,
                U.BranchId,
                B.BranchName,
                EDS.StartTime,
                EDS.EndTime,
                EDS.BreakMinutes,
                EDS.CreatedAt,
                EDS.UpdatedAt
            FROM Users U

            LEFT JOIN Departments D
                ON D.Id = U.DepartmentId

            LEFT JOIN Branches B
                ON B.Id = U.BranchId

            OUTER APPLY (
                SELECT TOP 1
                    DS.StartTime,
                    DS.EndTime,
                    DS.BreakMinutes,
                    DS.CreatedAt,
                    DS.UpdatedAt
                FROM EmployeeDefaultSchedules DS
                WHERE DS.UserId = U.Id
                  AND DS.IsActive = 1
                ORDER BY DS.Id DESC
            ) EDS

            WHERE U.Aktif = 1
        
        """

        parameters = []

        manager_roles = [
            "manager",
            "branchmanager",
            "branch manager"
        ]

        hr_roles = [
            "admin",
            "hr",
            "ik"
        ]

        # Şube müdürü yalnızca kendi şubesindeki çalışanları görür
        if role in manager_roles:
            if current_branch_id is None:
                return {
                    "status": "error",
                    "message": "Şube müdürünün şube bilgisi bulunamadı."
                }

            query += """
                AND U.BranchId = ?
            """

            parameters.append(current_branch_id)

        # İK ve admin tüm çalışanları görebilir
        elif role in hr_roles:

            # branch_id None veya 0 ise tüm şubeler getirilir
            if branch_id is not None and branch_id > 0:
                query += """
                    AND U.BranchId = ?
                """

                parameters.append(branch_id)

        else:
            return {
                "status": "error",
                "message": "Bu işlem için yetkiniz yok."
            }

        query += """
            ORDER BY
                B.BranchName,
                D.DepartmentName,
                U.Ad,
                U.Soyad
        """

        cursor.execute(query, tuple(parameters))

        rows = cursor.fetchall()

        employees = []

        for row in rows:
            default_start_time = (
                row[8].strftime("%H:%M")
                if row[8] is not None
                else None
            )

            default_end_time = (
                row[9].strftime("%H:%M")
                if row[9] is not None
                else None
            )

            employees.append({
                "id": row[0],
                "name": f"{row[1] or ''} {row[2] or ''}".strip(),
                "person_code": row[3],
                "department_id": row[4],
                "department_name": row[5],
                "branch_id": row[6],
                "branch_name": row[7],
                "default_start_time": default_start_time,
                "default_end_time": default_end_time,
                "default_break_minutes": row[10],
                "schedule_created_at": (
                    row[11].strftime("%d.%m.%Y")
                    if row[11] is not None
                    else None
                ),
                "schedule_updated_at": (
                    row[12].strftime("%d.%m.%Y")
                    if row[12] is not None
                    else None
                ),
            })

        return {
            "status": "success",
            "branch_id": (
                current_branch_id
                if role in manager_roles
                else (
                    branch_id
                    if branch_id is not None and branch_id > 0
                    else None
                )
            ),
            "employee_count": len(employees),
            "employees": employees
        }

    except Exception as e:
        return {
            "status": "error",
            "message": f"Çalışanlar alınamadı: {str(e)}"
        }

    finally:
        conn.close()

@app.get("/schedule/defaults")
def get_default_schedules(
    user_id: int,
    branch_id: int | None = None,
):
    conn = get_connection()
    cursor = conn.cursor()

    try:
        # İşlemi yapan kullanıcıyı bul
        cursor.execute(
            """
            SELECT
                Role,
                BranchId
            FROM Users
            WHERE Id = ?
              AND Aktif = 1
            """,
            (user_id,),
        )

        requester = cursor.fetchone()

        if not requester:
            return {
                "status": "error",
                "message": "Kullanıcı bulunamadı.",
            }

        role = str(requester[0] or "").strip().lower()
        requester_branch_id = requester[1]

        # Sorgu Users tablosundan başlıyor.
        # Böylece planı olmayan çalışanlar da gelir.
        query = """
            SELECT
                EDS.Id,
                U.Id AS UserId,
                U.Ad,
                U.Soyad,
                U.BranchId,
                B.BranchName,
                EDS.StartDate,
                EDS.EndDate,
                EDS.StartTime,
                EDS.EndTime,
                EDS.BreakMinutes,
                EDS.Monday,
                EDS.Tuesday,
                EDS.Wednesday,
                EDS.Thursday,
                EDS.Friday,
                EDS.Saturday,
                EDS.Sunday,
                EDS.IsActive
            FROM Users U

            LEFT JOIN Branches B
                ON B.Id = U.BranchId

            OUTER APPLY (
                SELECT TOP 1
                    S.Id,
                    S.StartDate,
                    S.EndDate,
                    S.StartTime,
                    S.EndTime,
                    S.BreakMinutes,
                    S.Monday,
                    S.Tuesday,
                    S.Wednesday,
                    S.Thursday,
                    S.Friday,
                    S.Saturday,
                    S.Sunday,
                    S.IsActive
                FROM EmployeeDefaultSchedules S
                WHERE S.UserId = U.Id
                  AND S.IsActive = 1
                ORDER BY
                    S.StartDate DESC,
                    S.Id DESC
            ) EDS

            WHERE U.Aktif = 1
        """

        params = []

        # Şube müdürü yalnızca kendi şubesini görür
        if role == "branchmanager":
            query += """
                AND U.BranchId = ?
            """
            params.append(requester_branch_id)

        # Admin veya İK şube filtresi gönderdiyse
        elif branch_id is not None:
            query += """
                AND U.BranchId = ?
            """
            params.append(branch_id)

        query += """
            ORDER BY
                U.Ad,
                U.Soyad
        """

        cursor.execute(query, tuple(params))
        rows = cursor.fetchall()

        schedules = []

        day_columns = [
            ("Pazartesi", 11),
            ("Salı", 12),
            ("Çarşamba", 13),
            ("Perşembe", 14),
            ("Cuma", 15),
            ("Cumartesi", 16),
            ("Pazar", 17),
        ]

        for row in rows:
            working_days = [
                day_name
                for day_name, index in day_columns
                if bool(row[index])
            ]

            schedules.append({
                "id": row[0],
                "user_id": row[1],
                "employee_name": (
                    f"{row[2] or ''} {row[3] or ''}"
                ).strip(),
                "branch_id": row[4],
                "branch_name": row[5] or "-",

                "start_date": (
                    row[6].isoformat()
                    if row[6] is not None
                    else None
                ),

                "end_date": (
                    row[7].isoformat()
                    if row[7] is not None
                    else None
                ),

                "start_time": (
                    row[8].strftime("%H:%M")
                    if row[8] is not None
                    else "-"
                ),

                "end_time": (
                    row[9].strftime("%H:%M")
                    if row[9] is not None
                    else "-"
                ),

                "break_minutes": row[10] or 0,
                "working_days": working_days,

                # Planı olmayan çalışanı anlamak için
                "has_schedule": row[0] is not None,

                "is_active": (
                    bool(row[18])
                    if row[0] is not None
                    else None
                ),

            })

        return {
            "status": "success",
            "schedules": schedules,
        }

    except Exception as error:
        return {
            "status": "error",
            "message": (
                "Normal çalışma planları alınamadı: "
                f"{error}"
            ),
        }

    finally:
        conn.close()

@app.post("/schedule/default")
def create_default_schedule(data: dict = Body(...)):
    conn = get_connection()
    cursor = conn.cursor()

    try:
        # -----------------------------
        # 1. Gelen veriler
        # -----------------------------
        user_id = data.get("user_id")
        employee_id = data.get("employee_id")

        start_date = data.get("start_date")
        end_date = data.get("end_date")

        start_time = data.get("start_time")
        end_time = data.get("end_time")

        break_minutes = data.get("break_minutes")

        monday = bool(data.get("monday", False))
        tuesday = bool(data.get("tuesday", False))
        wednesday = bool(data.get("wednesday", False))
        thursday = bool(data.get("thursday", False))
        friday = bool(data.get("friday", False))
        saturday = bool(data.get("saturday", False))
        sunday = bool(data.get("sunday", False))

        if user_id is None:
            return {
                "status": "error",
                "message": "İşlemi yapan kullanıcı bilgisi eksik."
            }

        if employee_id is None:
            return {
                "status": "error",
                "message": (
                    "Çalışma planı oluşturulacak "
                    "personel belirtilmedi."
                )
            }

        if not start_date:
            return {
                "status": "error",
                "message": "Başlangıç tarihi zorunludur."
            }

        if not start_time or not end_time:
            return {
                "status": "error",
                "message": (
                    "Giriş ve çıkış saatleri zorunludur."
                )
            }

        if not any([
            monday,
            tuesday,
            wednesday,
            thursday,
            friday,
            saturday,
            sunday
        ]):
            return {
                "status": "error",
                "message": (
                    "En az bir çalışma günü seçilmelidir."
                )
            }

        # -----------------------------
        # 2. Mola kontrolü
        # -----------------------------
        try:
            parsed_break_minutes = int(break_minutes)
        except (TypeError, ValueError):
            return {
                "status": "error",
                "message": (
                    "Mola süresi geçerli bir sayı olmalıdır."
                )
            }

        if parsed_break_minutes < 0:
            return {
                "status": "error",
                "message": "Mola süresi negatif olamaz."
            }

        # -----------------------------
        # 3. Tarih kontrolü
        # -----------------------------
        try:
            parsed_start_date = date.fromisoformat(
                str(start_date)
            )

            parsed_end_date = (
                date.fromisoformat(str(end_date))
                if end_date
                else None
            )
        except ValueError:
            return {
                "status": "error",
                "message": (
                    "Tarih formatı YYYY-MM-DD olmalıdır."
                )
            }

        if (
            parsed_end_date is not None
            and parsed_end_date < parsed_start_date
        ):
            return {
                "status": "error",
                "message": (
                    "Bitiş tarihi başlangıç tarihinden "
                    "önce olamaz."
                )
            }

        # -----------------------------
        # 4. Saat kontrolü
        # -----------------------------
        try:
            parsed_start_time = time.fromisoformat(
                str(start_time)
            )

            parsed_end_time = time.fromisoformat(
                str(end_time)
            )
        except ValueError:
            return {
                "status": "error",
                "message": (
                    "Saatler HH:mm veya HH:mm:ss "
                    "formatında olmalıdır."
                )
            }

        if parsed_start_time == parsed_end_time:
            return {
                "status": "error",
                "message": (
                    "Giriş ve çıkış saatleri aynı olamaz."
                )
            }

        # -----------------------------
        # 5. İşlemi yapan kullanıcı
        # -----------------------------
        cursor.execute(
            """
            SELECT
                Role,
                BranchId
            FROM Users
            WHERE Id = ?
              AND Aktif = 1
            """,
            (user_id,)
        )

        current_user = cursor.fetchone()

        if not current_user:
            return {
                "status": "error",
                "message": (
                    "İşlemi yapan kullanıcı bulunamadı."
                )
            }

        role = str(
            current_user[0] or ""
        ).strip().lower()

        current_branch_id = current_user[1]

        if role not in [
            "admin",
            "hr",
            "branchmanager"
        ]:
            return {
                "status": "error",
                "message": "Bu işlem için yetkiniz yok."
            }

        # -----------------------------
        # 6. Personeli kontrol et
        # -----------------------------
        cursor.execute(
            """
            SELECT
                Id,
                BranchId,
                Aktif
            FROM Users
            WHERE Id = ?
            """,
            (employee_id,)
        )

        employee = cursor.fetchone()

        if not employee:
            return {
                "status": "error",
                "message": "Personel bulunamadı."
            }

        employee_branch_id = employee[1]
        employee_active = bool(employee[2])

        if not employee_active:
            return {
                "status": "error",
                "message": (
                    "Pasif personel için çalışma planı "
                    "oluşturulamaz."
                )
            }

        # Şube müdürü yalnızca kendi şubesine plan atayabilir
        if (
            role == "branchmanager"
            and employee_branch_id != current_branch_id
        ):
            return {
                "status": "error",
                "message": (
                    "Yalnızca kendi şubenizdeki "
                    "personeller için çalışma planı "
                    "oluşturabilirsiniz."
                )
            }

        # -----------------------------
        # 7. Tarih çakışması kontrolü
        # -----------------------------
        cursor.execute(
            """
            SELECT TOP 1 Id
            FROM EmployeeDefaultSchedules
            WHERE UserId = ?
              AND IsActive = 1
              AND StartDate <= ISNULL(
                    ?,
                    '9999-12-31'
                  )
              AND (
                    EndDate IS NULL
                    OR EndDate >= ?
                  )
            """,
            (
                employee_id,
                parsed_end_date,
                parsed_start_date
            )
        )

        overlapping_schedule = cursor.fetchone()

        if overlapping_schedule:
            return {
                "status": "error",
                "message": (
                    "Bu personelin seçilen tarih "
                    "aralığıyla çakışan başka bir "
                    "normal çalışma planı bulunuyor."
                )
            }

        # -----------------------------
        # 8. Yeni planı oluştur
        # -----------------------------
        cursor.execute(
            """
            INSERT INTO EmployeeDefaultSchedules
            (
                UserId,
                StartDate,
                EndDate,
                StartTime,
                EndTime,
                BreakMinutes,
                Monday,
                Tuesday,
                Wednesday,
                Thursday,
                Friday,
                Saturday,
                Sunday,
                IsActive
            )
            OUTPUT INSERTED.Id
            VALUES
            (
                ?, ?, ?, ?, ?, ?,
                ?, ?, ?, ?, ?, ?, ?,
                1
            )
            """,
            (
                employee_id,
                parsed_start_date,
                parsed_end_date,
                parsed_start_time,
                parsed_end_time,
                parsed_break_minutes,
                monday,
                tuesday,
                wednesday,
                thursday,
                friday,
                saturday,
                sunday
            )
        )

        new_schedule = cursor.fetchone()
        schedule_id = new_schedule[0]

        conn.commit()

        return {
            "status": "success",
            "message": (
                "Normal çalışma planı oluşturuldu."
            ),
            "schedule_id": schedule_id,
            "employee_id": employee_id,
            "start_date": (
                parsed_start_date.isoformat()
            ),
            "end_date": (
                parsed_end_date.isoformat()
                if parsed_end_date
                else None
            ),
            "start_time": (
                parsed_start_time.strftime("%H:%M")
            ),
            "end_time": (
                parsed_end_time.strftime("%H:%M")
            ),
            "break_minutes": parsed_break_minutes,
            "working_days": {
                "monday": monday,
                "tuesday": tuesday,
                "wednesday": wednesday,
                "thursday": thursday,
                "friday": friday,
                "saturday": saturday,
                "sunday": sunday
            }
        }

    except Exception as e:
        conn.rollback()

        return {
            "status": "error",
            "message": (
                "Normal çalışma planı "
                f"oluşturulamadı: {str(e)}"
            )
        }

    finally:
        conn.close()
        
@app.put("/schedule/default")
def update_default_schedule(data: dict = Body(...)):
    conn = get_connection()
    cursor = conn.cursor()

    try:
        # -----------------------------
        # 1. Gelen veriler
        # -----------------------------
        user_id = data.get("user_id")
        schedule_id = data.get("schedule_id")
        start_date = data.get("start_date")
        end_date = data.get("end_date")
        start_time = data.get("start_time")
        end_time = data.get("end_time")
        break_minutes = data.get("break_minutes")

        if user_id is None:
            return {
                "status": "error",
                "message": "İşlemi yapan kullanıcı bilgisi eksik."
            }

        if schedule_id is None:
            return {
                "status": "error",
                "message": "Düzenlenecek çalışma planı belirtilmedi."
            }

        if not start_date:
            return {
                "status": "error",
                "message": "Başlangıç tarihi zorunludur."
            }

        if not start_time or not end_time:
            return {
                "status": "error",
                "message": "Giriş ve çıkış saatleri zorunludur."
            }

        # -----------------------------
        # 2. Mola kontrolü
        # -----------------------------
        try:
            parsed_break_minutes = int(break_minutes)
        except (TypeError, ValueError):
            return {
                "status": "error",
                "message": "Mola süresi geçerli bir sayı olmalıdır."
            }

        if parsed_break_minutes < 0:
            return {
                "status": "error",
                "message": "Mola süresi negatif olamaz."
            }

        # -----------------------------
        # 3. Tarih kontrolü
        # -----------------------------
        try:
            parsed_start_date = date.fromisoformat(
                str(start_date)
            )

            parsed_end_date = (
                date.fromisoformat(str(end_date))
                if end_date
                else None
            )
        except ValueError:
            return {
                "status": "error",
                "message": "Tarih formatı YYYY-MM-DD olmalıdır."
            }

        if (
            parsed_end_date is not None
            and parsed_end_date < parsed_start_date
        ):
            return {
                "status": "error",
                "message": (
                    "Bitiş tarihi başlangıç tarihinden "
                    "önce olamaz."
                )
            }

        # -----------------------------
        # 4. Saat kontrolü
        # -----------------------------
        try:
            parsed_start_time = time.fromisoformat(
                str(start_time)
            )

            parsed_end_time = time.fromisoformat(
                str(end_time)
            )
        except ValueError:
            return {
                "status": "error",
                "message": (
                    "Saatler HH:mm veya HH:mm:ss "
                    "formatında olmalıdır."
                )
            }

        if parsed_start_time == parsed_end_time:
            return {
                "status": "error",
                "message": "Giriş ve çıkış saatleri aynı olamaz."
            }

        # -----------------------------
        # 5. İşlemi yapan kullanıcı
        # -----------------------------
        cursor.execute(
            """
            SELECT
                Role,
                BranchId
            FROM Users
            WHERE Id = ?
              AND Aktif = 1
            """,
            (user_id,)
        )

        current_user = cursor.fetchone()

        if not current_user:
            return {
                "status": "error",
                "message": "İşlemi yapan kullanıcı bulunamadı."
            }

        role = str(current_user[0] or "").strip().lower()
        current_branch_id = current_user[1]

        if role not in ["admin", "hr", "branchmanager"]:
            return {
                "status": "error",
                "message": "Bu işlem için yetkiniz yok."
            }

        # -----------------------------
        # 6. Düzenlenecek planı bul
        # -----------------------------
        cursor.execute(
            """
            SELECT
                EDS.Id,
                EDS.UserId,
                U.BranchId,
                U.Role,
                U.Aktif
            FROM EmployeeDefaultSchedules EDS
            INNER JOIN Users U
                ON U.Id = EDS.UserId
            WHERE EDS.Id = ?
            """,
            (schedule_id,)
        )

        schedule = cursor.fetchone()

        if not schedule:
            return {
                "status": "error",
                "message": "Çalışma planı bulunamadı."
            }

        employee_id = schedule[1]
        employee_branch_id = schedule[2]
        employee_role = str(
            schedule[3] or ""
        ).strip().lower()
        employee_active = bool(schedule[4])

        if not employee_active:
            return {
                "status": "error",
                "message": (
                    "Pasif personelin çalışma planı "
                    "düzenlenemez."
                )
            }

        if employee_role in [
            "admin",
            "hr",
            "branchmanager"
        ]:
            return {
                "status": "error",
                "message": (
                    "Bu kullanıcı için personel çalışma "
                    "planı düzenlenemez."
                )
            }

        if (
            role == "branchmanager"
            and employee_branch_id != current_branch_id
        ):
            return {
                "status": "error",
                "message": (
                    "Yalnızca kendi şubenizdeki personellerin "
                    "çalışma planını düzenleyebilirsiniz."
                )
            }

        # -----------------------------
        # 7. Tarih çakışması kontrolü
        # -----------------------------
        cursor.execute(
            """
            SELECT TOP 1 Id
            FROM EmployeeDefaultSchedules
            WHERE UserId = ?
              AND Id <> ?
              AND IsActive = 1
              AND StartDate <= ISNULL(?, '9999-12-31')
              AND (
                    EndDate IS NULL
                    OR EndDate >= ?
                  )
            """,
            (
                employee_id,
                schedule_id,
                parsed_end_date,
                parsed_start_date
            )
        )

        overlapping_schedule = cursor.fetchone()

        if overlapping_schedule:
            return {
                "status": "error",
                "message": (
                    "Bu personelin seçilen tarih aralığıyla "
                    "çakışan başka bir çalışma planı bulunuyor."
                )
            }

        # -----------------------------
        # 8. Mevcut planı güncelle
        # -----------------------------
        cursor.execute(
            """
            UPDATE EmployeeDefaultSchedules
            SET
                StartDate = ?,
                EndDate = ?,
                StartTime = ?,
                EndTime = ?,
                BreakMinutes = ?,
                UpdatedAt = GETDATE(),
                UpdatedBy = ?
            WHERE Id = ?
            """,
            (
                parsed_start_date,
                parsed_end_date,
                parsed_start_time,
                parsed_end_time,
                parsed_break_minutes,
                user_id,
                schedule_id
            )
        )

        conn.commit()

        return {
            "status": "success",
            "message": "Normal çalışma planı güncellendi.",
            "schedule_id": schedule_id,
            "employee_id": employee_id,
            "start_date": parsed_start_date.isoformat(),
            "end_date": (
                parsed_end_date.isoformat()
                if parsed_end_date
                else None
            ),
            "start_time": parsed_start_time.strftime("%H:%M"),
            "end_time": parsed_end_time.strftime("%H:%M"),
            "break_minutes": parsed_break_minutes
        }

    except Exception as e:
        conn.rollback()

        return {
            "status": "error",
            "message": (
                "Normal çalışma planı güncellenemedi: "
                f"{str(e)}"
            )
        }

    finally:
        conn.close()

@app.post("/schedule")
def create_schedule(data: ScheduleCreateRequest):
    conn = get_connection()
    cursor = conn.cursor()

    try:
        if not data.employee_ids:
            return {
                "status": "error",
                "message": "En az bir personel seçilmelidir."
            }

        today=date.today()
        if data.start_date < today:
            return {
                "status": "error",
                "message": "Geçmiş tarihe vardiya atanamaz."
            }     

        if data.end_date < today:
            return {
                "status": "error",
                "message": "Vardiya bitiş tarihi geçmiş bir tarih olamaz."
            }
        if data.end_date < data.start_date:
            return {
                "status": "error",
                "message": "Bitiş tarihi başlangıç tarihinden önce olamaz."
            }

        if data.break_minutes < 0:
            return {
                "status": "error",
                "message": "Mola süresi negatif olamaz."
            }

        # İşlemi yapan kullanıcının rolünü ve şubesini veritabanından al
        cursor.execute("""
            SELECT
                Role,
                BranchId
            FROM Users
            WHERE Id = ?
              AND Aktif = 1
        """, (data.user_id,))

        current_user = cursor.fetchone()

        if not current_user:
            return {
                "status": "error",
                "message": "İşlemi yapan kullanıcı bulunamadı."
            }

        current_role = str(current_user[0]).strip().lower()
        current_branch_id = current_user[1]

        if current_role not in ["admin", "hr", "branchmanager"]:
            return {
                "status": "error",
                "message": "Bu işlem için yetkiniz yok."
            }

        if current_role == "branchmanager" and current_branch_id is None:
            return {
                "status": "error",
                "message": "Şube müdürünün şube bilgisi bulunamadı."
            }

        inserted_count = 0

        for employee_id in data.employee_ids:
            # Personelin aktif olup olmadığını ve şubesini kontrol et
            cursor.execute("""
                SELECT
                    BranchId
                FROM Users
                WHERE Id = ?
                  AND Aktif = 1
            """, (employee_id,))

            employee = cursor.fetchone()

            if not employee:
                conn.rollback()

                return {
                    "status": "error",
                    "message": (
                        f"{employee_id} numaralı personel bulunamadı "
                        "veya aktif değil."
                    )
                }

            employee_branch_id = employee[0]

            # Şube müdürü sadece kendi şubesine vardiya atayabilir
            if (
                current_role == "branchmanager"
                and employee_branch_id != current_branch_id
            ):
                conn.rollback()

                return {
                    "status": "error",
                    "message": (
                        "Şube müdürü yalnızca kendi şubesindeki "
                        "personellere vardiya atayabilir."
                    )
                }

            # Aynı personelin tarihleriyle çakışan aktif vardiyası var mı?
            cursor.execute("""
                SELECT TOP 1
                    Id
                FROM EmployeeWorkSchedules
                WHERE UserId = ?
                  AND IsActive = 1
                  AND StartDate <= ?
                  AND EndDate >= ?
            """, (
                employee_id,
                data.end_date,
                data.start_date
            ))

            overlapping_schedule = cursor.fetchone()

            if overlapping_schedule:
                conn.rollback()

                return {
                    "status": "error",
                    "message": (
                        f"{employee_id} numaralı personelin seçilen "
                        "tarih aralığında başka bir vardiyası bulunuyor."
                    )
                }

            cursor.execute("""
                INSERT INTO EmployeeWorkSchedules (
                    UserId,
                    StartDate,
                    EndDate,
                    StartTime,
                    EndTime,
                    BreakMinutes,
                    IsWorkingDay,
                    Description,
                    IsActive,
                    CreatedAt,
                    CreatedBy
                )
                VALUES (
                    ?,
                    ?,
                    ?,
                    ?,
                    ?,
                    ?,
                    1,
                    ?,
                    1,
                    GETDATE(),
                    ?
                )
            """, (
                employee_id,
                data.start_date,
                data.end_date,
                data.start_time,
                data.end_time,
                data.break_minutes,
                data.description,
                data.user_id
            ))

            inserted_count += 1

        conn.commit()

        return {
            "status": "success",
            "message": (
                f"{inserted_count} personele vardiya başarıyla atandı."
            ),
            "inserted_count": inserted_count
        }

    except Exception as e:
        conn.rollback()

        return {
            "status": "error",
            "message": f"Vardiya kaydedilemedi: {str(e)}"
        }

    finally:
        conn.close()
        
@app.post("/create-user")
def create_user(data: UserCreate):
    conn = get_connection()
    cursor = conn.cursor()

    try:
        # -------------------------------------------------
        # 1. İşlemi yapan kullanıcının admin olduğunu kontrol et
        # -------------------------------------------------
        cursor.execute(
            """
            SELECT Role
            FROM Users
            WHERE Id = ?
              AND Aktif = 1
            """,
            (data.admin_id,)
        )

        admin = cursor.fetchone()

        if not admin or str(admin[0]).strip().lower() != "admin":
            return {
                "status": "error",
                "message": "Bu işlem için admin yetkisi gerekiyor"
            }

        # -------------------------------------------------
        # 2. Gelen alanları temizle
        # -------------------------------------------------
        tckn = data.tckn.strip()
        ad = data.ad.strip()
        soyad = data.soyad.strip()
        password = data.password.strip()
        role = data.role.strip()
        person_code = data.person_code.strip()

        # -------------------------------------------------
        # 3. Zorunlu alan kontrolleri
        # -------------------------------------------------
        if (
            not tckn
            or not ad
            or not soyad
            or not password
            or not person_code
        ):
            return {
                "status": "error",
                "message": (
                    "Ad, soyad, TC kimlik numarası, şifre "
                    "ve personel kodu zorunludur"
                )
            }

        if len(tckn) != 11 or not tckn.isdigit():
            return {
                "status": "error",
                "message": "TC kimlik numarası 11 haneli olmalıdır"
            }

        # -------------------------------------------------
        # 4. Rol değerini standartlaştır
        # -------------------------------------------------
        role_map = {
            "personel": "Personel",
            "branchmanager": "BranchManager",
            "admin": "Admin",
        }

        normalized_role = role_map.get(role.lower())

        if normalized_role is None:
            return {
                "status": "error",
                "message": (
                    "Rol yalnızca Personel, Şube Müdürü "
                    "veya Admin olabilir"
                )
            }

        # -------------------------------------------------
        # 5. Aynı TC daha önce kullanılmış mı?
        # -------------------------------------------------
        cursor.execute(
            """
            SELECT Id
            FROM Users
            WHERE TCKimlikNo = ?
            """,
            (tckn,)
        )

        if cursor.fetchone():
            return {
                "status": "error",
                "message": (
                    "Bu TC kimlik numarasıyla kayıtlı "
                    "bir kullanıcı var"
                )
            }

        # -------------------------------------------------
        # 6. Aynı personel kodu kullanılmış mı?
        # -------------------------------------------------
        cursor.execute(
            """
            SELECT Id
            FROM Users
            WHERE PersonCode = ?
            """,
            (person_code,)
        )

        if cursor.fetchone():
            return {
                "status": "error",
                "message": "Bu personel kodu daha önce kullanılmış"
            }

        # -------------------------------------------------
        # 7. Departman kontrolü
        # -------------------------------------------------
        cursor.execute(
            """
            SELECT Id
            FROM Departments
            WHERE Id = ?
            """,
            (data.department_id,)
        )

        if not cursor.fetchone():
            return {
                "status": "error",
                "message": "Seçilen departman bulunamadı"
            }

        # -------------------------------------------------
        # 8. Şube kontrolü
        # -------------------------------------------------
        cursor.execute(
            """
            SELECT Id
            FROM Branches
            WHERE Id = ?
            """,
            (branch_id,)
        )

        if not cursor.fetchone():
            return {
                "status": "error",
                "message": "Seçilen şube bulunamadı"
            }

        # -------------------------------------------------
        # 9. Kullanıcıyı ekle ve oluşan UserId değerini al
        # -------------------------------------------------
        cursor.execute(
            """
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
                CreatedAt,
                Role,
                PersonCode
            )
            OUTPUT INSERTED.Id
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                tckn,
                ad,
                soyad,
                password,
                None,
                1,
                data.department_id,
                branch_id,
                datetime.now(),
                normalized_role,
                person_code
            )
        )

        inserted_user = cursor.fetchone()

        if not inserted_user:
            raise Exception("Oluşturulan kullanıcının Id değeri alınamadı")

        new_user_id = inserted_user[0]

        # -------------------------------------------------
        # 10. Varsayılan çalışma planını oluştur
        #
        # 09:00 - 18:30
        # 90 dakika mola
        # Pazartesi-Cumartesi çalışma
        # Pazar tatil
        # -------------------------------------------------
        cursor.execute(
            """
            INSERT INTO EmployeeDefaultSchedules
            (
                UserId,
                StartTime,
                EndTime,
                BreakMinutes,
                Monday,
                Tuesday,
                Wednesday,
                Thursday,
                Friday,
                Saturday,
                Sunday,
                IsActive,
                CreatedAt,
                CreatedBy
            )
            VALUES
            (
                ?, ?, ?, ?,
                1, 1, 1, 1, 1, 1, 0,
                1, ?, ?
            )
            """,
            (
                new_user_id,
                "09:00",
                "18:30",
                90,
                datetime.now(),
                data.admin_id
            )
        )

        # Kullanıcı ve çalışma planını birlikte kaydet
        conn.commit()

        return {
            "status": "success",
            "message": (
                "Kullanıcı ve varsayılan çalışma planı "
                "başarıyla oluşturuldu"
            ),
            "data": {
                "user_id": new_user_id,
                "default_schedule": {
                    "start_time": "09:00",
                    "end_time": "18:30",
                    "break_minutes": 90,
                    "working_days": [
                        "Monday",
                        "Tuesday",
                        "Wednesday",
                        "Thursday",
                        "Friday",
                        "Saturday"
                    ]
                }
            }
        }

    except Exception as e:
        conn.rollback()

        return {
            "status": "error",
            "message": f"Kullanıcı oluşturulamadı: {str(e)}"
        }

    finally:
        conn.close()

@app.put("/admin/update-employee")
def update_employee(data: UpdateEmployeeRequest):
    conn = None

    try:
        conn = get_connection()
        cursor = conn.cursor()

        cursor.execute("""
            SELECT Id
            FROM Users
            WHERE Id = ?
        """, (data.employee_id,))

        if not cursor.fetchone():
            return {
                "status": "error",
                "message": "Çalışan bulunamadı."
            }

        cursor.execute("""
            SELECT Id
            FROM Users
            WHERE TCKimlikNo = ?
              AND Id <> ?
        """, (
            data.tckn.strip(),
            data.employee_id
        ))

        if cursor.fetchone():
            return {
                "status": "error",
                "message": (
                    "Bu TC Kimlik Numarası başka bir "
                    "çalışanda kayıtlı."
                )
            }

        cursor.execute("""
            SELECT Id
            FROM Users
            WHERE PersonCode = ?
              AND Id <> ?
        """, (
            data.person_code.strip(),
            data.employee_id
        ))

        if cursor.fetchone():
            return {
                "status": "error",
                "message": (
                    "Bu personel kodu başka bir "
                    "çalışanda kayıtlı."
                )
            }

        if data.password and data.password.strip():
            cursor.execute("""
                UPDATE Users
                SET
                    Ad = ?,
                    Soyad = ?,
                    TCKimlikNo = ?,
                    Password = ?,
                    PersonCode = ?,
                    DepartmentId = ?,
                    BranchId = ?,
                    Role = ?,
                    Aktif = ?,
                    DeviceId = ?
                WHERE Id = ?
            """, (
                data.ad.strip(),
                data.soyad.strip(),
                data.tckn.strip(),
                data.password.strip(),
                data.person_code.strip(),
                data.department_id,
                branch_id,
                data.role.strip(),
                1 if data.aktif else 0,
                data.device_id.strip()
                    if data.device_id and data.device_id.strip()
                    else None,
                data.employee_id
            ))
        else:
            cursor.execute("""
                UPDATE Users
                SET
                    Ad = ?,
                    Soyad = ?,
                    TCKimlikNo = ?,
                    PersonCode = ?,
                    DepartmentId = ?,
                    BranchId = ?,
                    Role = ?,
                    Aktif = ?,
                    DeviceId = ?
                WHERE Id = ?
            """, (
                data.ad.strip(),
                data.soyad.strip(),
                data.tckn.strip(),
                data.person_code.strip(),
                data.department_id,
                branch_id,
                data.role.strip(),
                1 if data.aktif else 0,
                data.device_id.strip()
                    if data.device_id and data.device_id.strip()
                    else None,
                data.employee_id
            ))

        conn.commit()

        return {
            "status": "success",
            "message": "Çalışan bilgileri güncellendi."
        }

    except Exception as e:
        if conn:
            conn.rollback()

        return {
            "status": "error",
            "message": f"Çalışan güncellenemedi: {str(e)}"
        }

    finally:
        if conn:
            conn.close()
            
@app.post("/verify-qr")
def verify_qr(data: VerifyQRRequest):

    conn = get_connection()
    cursor = conn.cursor()

    now = datetime.now()
    today = now.date()

    try:
        # --------------------------------------------------
        # 1. QR okuyucunun cihaz adını al
        # --------------------------------------------------
        scanner_device_name = data.device_name 

        if not scanner_device_name:
            return {
                "status": "error",
                "message": "QR okuyucu cihaz bilgisi gönderilmedi."
            }

        scanner_device_name = scanner_device_name.strip()

        # --------------------------------------------------
        # 2. Scanners tablosundan okuyucunun şubesini bul
        # --------------------------------------------------
        cursor.execute("""
            SELECT
                Id,
                BranchId
            FROM Scanners
            WHERE DeviceName = ?
              AND IsActive = 1
        """, (scanner_device_name,))

        scanner = cursor.fetchone()

        if not scanner:
            return {
                "status": "error",
                "message": (
                    "QR okuyucu sisteme kayıtlı değil "
                    "veya cihaz pasif durumda."
                )
            }

        scanner_id = scanner[0]
        branch_id = scanner[1]

        if branch_id is None:
            return {
                "status": "error",
                "message": "QR okuyucu herhangi bir şubeye bağlanmamış."
            }

        # --------------------------------------------------
        # 3. QR doğrulama
        # --------------------------------------------------
        cursor.execute("""
            SELECT
                UserId,
                DeviceId,
                ExpiresAt,
                IsUsed
            FROM QRTokens
            WHERE Token = ?
        """, (data.token,))

        qr = cursor.fetchone()

        if not qr:
            return {
                "status": "error",
                "message": "QR bulunamadı."
            }

        user_id, qr_device_id, expires_at, is_used = qr

        if is_used:
            return {
                "status": "error",
                "message": "QR daha önce kullanılmış."
            }

        if now > expires_at:
            return {
                "status": "error",
                "message": "QR süresi dolmuş."
            }

        # --------------------------------------------------
        # 4. Kullanıcı ve telefon bilgilerini al
        # --------------------------------------------------
        cursor.execute("""
            SELECT
                DeviceId,
                Ad,
                Soyad,
                PersonCode,
                PhotoUrl
            FROM Users
            WHERE Id = ?
        """, (user_id,))

        user = cursor.fetchone()

        if not user:
            return {
                "status": "error",
                "message": "Kullanıcı bulunamadı."
            }

        registered_device_id = user[0]
        person_name = user[1]
        person_surname = user[2]
        person_code = user[3]
        photo_url = user[4]

        # İlk kez QR okutuyorsa kullanıcının telefonunu kaydet
        if registered_device_id is None:
            cursor.execute("""
                UPDATE Users
                SET DeviceId = ?
                WHERE Id = ?
            """, (
                qr_device_id,
                user_id
            ))

        # Kullanıcı farklı bir telefondan QR oluşturmuşsa reddet
        elif registered_device_id != qr_device_id:
            return {
                "status": "error",
                "message": (
                    "Bu kullanıcı sadece kendi kayıtlı "
                    "telefonundan QR okutabilir."
                )
            }

        # --------------------------------------------------
        # 5. Günün son hareketini bul
        # --------------------------------------------------
        cursor.execute("""
            SELECT TOP 1
                MovementType
            FROM AttendanceMovements
            WHERE UserId = ?
              AND WorkDate = ?
            ORDER BY MovementTime DESC
        """, (
            user_id,
            today
        ))

        last_movement = cursor.fetchone()

        # --------------------------------------------------
        # 6. CheckIn / CheckOut kararı
        # --------------------------------------------------
        if not last_movement:
            movement_type = "CheckIn"

        elif last_movement[0] == "CheckIn":
            movement_type = "CheckOut"

        else:
            movement_type = "CheckIn"

        # --------------------------------------------------
        # 7. Hareket kaydı
        # Buraya Scanners tablosundan bulunan BranchId yazılır
        # --------------------------------------------------
        cursor.execute("""
            INSERT INTO AttendanceMovements
            (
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
            movement_type,
            now,
            today
        ))

        # --------------------------------------------------
        # 8. AttendanceLogs kontrolü
        # --------------------------------------------------
        cursor.execute("""
            SELECT
                FirstCheckIn,
                LastCheckOut
            FROM AttendanceLogs
            WHERE UserId = ?
              AND WorkDate = ?
        """, (
            user_id,
            today
        ))

        log = cursor.fetchone()

        if not log:
            first_check_in = (
                now
                if movement_type == "CheckIn"
                else None
            )

            last_check_out = (
                now
                if movement_type == "CheckOut"
                else None
            )

            check_in_branch_id = (
                branch_id
                if movement_type == "CheckIn"
                else None
            )

            check_out_branch_id = (
                branch_id
                if movement_type == "CheckOut"
                else None
            )

            cursor.execute("""
                INSERT INTO AttendanceLogs
                (
                    UserId,
                    WorkDate,
                    FirstCheckIn,
                    LastCheckOut,
                    CheckInBranchId,
                    CheckOutBranchId,
                    NeedHRReview
                )
                VALUES (?, ?, ?, ?, ?, ?, ?)
            """, (
                user_id,
                today,
                first_check_in,
                last_check_out,
                check_in_branch_id,
                check_out_branch_id,
                0
            ))

        else:
            first_check_in = log[0]
            last_check_out = log[1]

            if movement_type == "CheckIn":
                if first_check_in is None:
                    first_check_in = now

                # Yeni girişte aktif çıkış bilgisi sıfırlanır
                last_check_out = None

            elif movement_type == "CheckOut":
                last_check_out = now

            need_hr = False

            if first_check_in and last_check_out:
                worked_time = last_check_out - first_check_in

                if worked_time.total_seconds() < 9 * 3600:
                    need_hr = True

            cursor.execute("""
                UPDATE AttendanceLogs
                SET
                    FirstCheckIn = ?,
                    LastCheckOut = ?,
                    CheckInBranchId =
                        COALESCE(CheckInBranchId, ?),
                    CheckOutBranchId = ?,
                    NeedHRReview = ?
                WHERE UserId = ?
                  AND WorkDate = ?
            """, (
                first_check_in,
                last_check_out,
                (
                    branch_id
                    if movement_type == "CheckIn"
                    else None
                ),
                (
                    branch_id
                    if movement_type == "CheckOut"
                    else None
                ),
                1 if need_hr else 0,
                user_id,
                today
            ))

        # --------------------------------------------------
        # 9. QR kullanıldı olarak işaretle
        # --------------------------------------------------
      

        cursor.execute("""
            SELECT Id
            FROM AttendanceLogs
            WHERE UserId = ?
             AND WorkDate = ?
""", (
            user_id,
            today,
))

        attendance_row = cursor.fetchone()

        if attendance_row:
           attendance_id = attendance_row[0]

           check_attendance_against_schedule(
              cursor=cursor,
              user_id=user_id,
              work_date=today,
              attendance_id=attendance_id,
              tolerance_minutes=15,
    )

        cursor.execute("""
           UPDATE QRTokens
           SET IsUsed = 1
           WHERE Token = ?
          """, (data.token,))


        conn.commit()

        # --------------------------------------------------
        # 10. QR okuyucuya gösterilecek cevap
        # --------------------------------------------------
        if movement_type == "CheckIn":
            movement_text = "Giriş işlemi başarılı"
        else:
            movement_text = "Çıkış işlemi başarılı"

        return {
            "status": "success",
            "message": movement_text,
            "movement": movement_type,
            "scanner": {
                "id": scanner_id,
                "device_name": scanner_device_name,
                "branch_id": branch_id
            },
            "person": {
                "id": user_id,
                "name": person_name,
                "surname": person_surname,
                "full_name": (
                    f"{person_name} {person_surname}"
                ),
                "person_code": person_code,
                "photo_url": photo_url
            }
        }

    except Exception as e:
        conn.rollback()

        return {
            "status": "error",
            "message": (
                "QR işlemi sırasında hata oluştu: "
                f"{str(e)}"
            )
        }

    finally:
        conn.close()

@app.post("/run-hr-check")
def run_hr_check():

    closed_count = close_unfinished_attendances()

    inserted_count = run_daily_schedule_review()

    return {
        "status": "success",
        "message": "İK kontrolü tamamlandı",
        "closed_count": closed_count,
        "missing_employee_count": inserted_count,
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
    D.DepartmentName,
    B.BranchName,
    A.WorkDate,
    A.FirstCheckIn,
    A.LastCheckOut
FROM AttendanceLogs A
INNER JOIN Users U
    ON A.UserId = U.Id
LEFT JOIN Departments D
    ON U.DepartmentId = D.Id
LEFT JOIN Branches B
    ON U.BranchId = B.Id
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
    "department": row[3] if row[3] else "-",
    "branch": row[4] if row[4] else "-",
    "date": str(row[5]),
    "checkIn": row[6].strftime("%H:%M") if row[6] else "-",
    "checkOut": row[7].strftime("%H:%M") if row[7] else "-",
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


@app.get("/admin/employees")
def get_employees():
    conn = get_connection()
    cursor = conn.cursor()

    try:
        cursor.execute("""
            SELECT
                U.Id,
                U.TCKimlikNo,
                U.Ad,
                U.Soyad,
                U.Aktif,
                U.Role,
                U.PersonCode,
                U.DepartmentId,
                U.BranchId,
                D.DepartmentName,
                B.BranchName,
                B.BranchCode,
                U.DeviceId     
            FROM Users U
            LEFT JOIN Departments D
                ON U.DepartmentId = D.Id
            LEFT JOIN Branches B
                ON U.BranchId = B.Id
            ORDER BY U.Ad, U.Soyad
        """)

        rows = cursor.fetchall()

        employees = []

        for row in rows:
            employees.append({
                "id": row[0],
                "tckn": row[1] or "-",
                "name": row[2] or "-",
                "surname": row[3] or "-",
                "is_active": bool(row[4]),
                "role": row[5] or "Personel",
                "person_code": row[6] or "-",
                "department_id": row[7] ,
                "branch_id": row[8] ,
                "department": row[9] or "-",
                "branch": row[10] or "-",
                "branch_code": row[11] or "-",
                "device_id": row[12] or "-",
            })

        return {
            "status": "success",
            "employees": employees,
        }

    except Exception as e:
        return {
            "status": "error",
            "message": f"Çalışanlar alınamadı: {str(e)}",
        }

    finally:
        conn.close()        

@app.put("/admin/employees/{employee_id}")
def update_employee(
    employee_id: int,
    data: EmployeeUpdateRequest,
):
    conn = get_connection()
    cursor = conn.cursor()

    try:
        ad = data.ad.strip()
        soyad = data.soyad.strip()
        role = data.role.strip()
        person_code = data.person_code.strip()

        if not ad or not soyad:
            return {
                "status": "error",
                "message": "Ad ve soyad boş bırakılamaz"
            }

        if not person_code:
            return {
                "status": "error",
                "message": "Personel kodu boş bırakılamaz"
            }

        if role.lower() not in ["admin", "personel"]:
            return {
                "status": "error",
                "message": "Rol yalnızca Admin veya Personel olabilir"
            }

        normalized_role = (
            "Admin"
            if role.lower() == "admin"
            else "Personel"
        )

        # Çalışan var mı?
        cursor.execute(
            """
            SELECT Id
            FROM Users
            WHERE Id = ?
            """,
            (employee_id,)
        )

        if not cursor.fetchone():
            return {
                "status": "error",
                "message": "Çalışan bulunamadı"
            }

        # Departman var mı?
        cursor.execute(
            """
            SELECT Id
            FROM Departments
            WHERE Id = ?
            """,
            (data.department_id,)
        )

        if not cursor.fetchone():
            return {
                "status": "error",
                "message": "Departman bulunamadı"
            }

        # Şube var mı?
        cursor.execute(
            """
            SELECT Id
            FROM Branches
            WHERE Id = ?
            """,
            (branch_id,)
        )

        if not cursor.fetchone():
            return {
                "status": "error",
                "message": "Şube bulunamadı"
            }

        # Personel kodu başka kullanıcıda var mı?
        cursor.execute(
            """
            SELECT Id
            FROM Users
            WHERE PersonCode = ?
              AND Id <> ?
            """,
            (
                person_code,
                employee_id,
            )
        )

        if cursor.fetchone():
            return {
                "status": "error",
                "message": "Bu personel kodu başka bir çalışan tarafından kullanılıyor"
            }

        cursor.execute(
            """
            UPDATE Users
            SET
                Ad = ?,
                Soyad = ?,
                DepartmentId = ?,
                BranchId = ?,
                Role = ?,
                PersonCode = ?
            WHERE Id = ?
            """,
            (
                ad,
                soyad,
                data.department_id,
                branch_id,
                normalized_role,
                person_code,
                employee_id,
            )
        )

        conn.commit()

        return {
            "status": "success",
            "message": "Çalışan bilgileri güncellendi"
        }

    except Exception as e:
        conn.rollback()

        return {
            "status": "error",
            "message": f"Çalışan güncellenemedi: {str(e)}"
        }

    finally:
        conn.close()        
     

@app.get("/admin/dashboard-summary")
def get_dashboard_summary():
    conn = None

    try:
        conn = get_connection()
        cursor = conn.cursor()

        # Toplam personel
        cursor.execute("""
            SELECT COUNT(*)
            FROM Users
        """)
        total_employees = cursor.fetchone()[0]

        # Bugün giriş yapan personel sayısı
        cursor.execute("""
            SELECT COUNT(DISTINCT UserId)
            FROM AttendanceMovements
            WHERE WorkDate = CAST(GETDATE() AS DATE)
              AND MovementType = 'CheckIn'
        """)
        checked_in_today = cursor.fetchone()[0]

        # İK incelemesi bekleyen kayıt sayısı
        cursor.execute("""
            SELECT COUNT(*)
            FROM AttendanceLogs
            WHERE NeedHRReview = 1
        """)
        pending_reviews = cursor.fetchone()[0]

        return {
            "status": "success",
            "summary": {
                "total_employees": total_employees,
                "checked_in_today": checked_in_today,
                "pending_reviews": pending_reviews
            }
        }

    except Exception as e:
        return {
            "status": "error",
            "message": f"Dashboard bilgileri alınamadı: {str(e)}"
        }

    finally:
        if conn:
            conn.close()     


@app.get("/export-jhr-xml")
def export_jhr_xml(
    start_date: date = Query(...),
    end_date: date = Query(...),
    branch_code: str = "ALL"
):
    conn = None

    try:
        # Başlangıç tarihi bitiş tarihinden sonra olamaz.
        if start_date > end_date:
            return {
                "status": "error",
                "message": (
                    "Başlangıç tarihi bitiş "
                    "tarihinden sonra olamaz."
                )
            }

        branch_code = branch_code.strip().upper()

        # Seçilen tarih aralığındaki toplam takvim günü
        selected_day_count = (
            end_date - start_date
        ).days + 1

        conn = get_connection()
        cursor = conn.cursor()

        # --------------------------------
        # Çalışanları şubeye göre getir
        # --------------------------------
        if branch_code == "ALL":
            cursor.execute("""
                SELECT
                    U.Id,
                    U.PersonCode,
                    U.Ad,
                    U.Soyad,
                    B.BranchCode
                FROM Users U
                INNER JOIN Branches B
                    ON B.Id = U.BranchId
                WHERE U.Aktif = 1
                ORDER BY U.PersonCode
            """)

        else:
            cursor.execute("""
                SELECT
                    U.Id,
                    U.PersonCode,
                    U.Ad,
                    U.Soyad,
                    B.BranchCode
                FROM Users U
                INNER JOIN Branches B
                    ON B.Id = U.BranchId
                WHERE U.Aktif = 1
                  AND RTRIM(B.BranchCode) = ?
                ORDER BY U.PersonCode
            """, (branch_code,))

        users = cursor.fetchall()

        # XML ana elementi
        root = ET.Element("PNTCARDS")

        for user in users:
            user_id = user[0]
            person_code = user[1]
            name = user[2]
            surname = user[3]

            # Şimdilik sorgudan geliyor; gerekirse
            # ileride XML'e ayrıca eklenebilir.
            user_branch_code = (
                str(user[4]).strip()
                if user[4]
                else ""
            )

            # PersonCode olmayan personel XML'e alınmaz.
            if (
                person_code is None
                or str(person_code).strip() == ""
            ):
                continue

            # --------------------------------
            # Seçilen tarih aralığındaki
            # çalışma bilgilerini getir
            # --------------------------------
            cursor.execute("""
                SELECT
                    COUNT(DISTINCT WorkDate)
                        AS WorkedDays,

                    COALESCE(
                        SUM(
                            CASE
                                WHEN FirstCheckIn IS NOT NULL
                                 AND LastCheckOut IS NOT NULL
                                THEN DATEDIFF(
                                    MINUTE,
                                    FirstCheckIn,
                                    LastCheckOut
                                )
                                ELSE 0
                            END
                        ),
                        0
                    ) AS TotalMinutes

                FROM AttendanceLogs

                WHERE UserId = ?
                  AND WorkDate >= ?
                  AND WorkDate <= ?
            """, (
                user_id,
                start_date,
                end_date
            ))

            attendance = cursor.fetchone()

            worked_days = int(
                attendance[0] or 0
            )

            total_minutes = int(
                attendance[1] or 0
            )

            total_hours = round(
                total_minutes / 60,
                2
            )

            non_worked_days = max(
                selected_day_count - worked_days,
                0
            )

            # --------------------------------
            # Personel XML kartı
            # --------------------------------
            card = ET.SubElement(
                root,
                "PNTCARD"
            )

            ET.SubElement(
                card,
                "PersonCode"
            ).text = str(person_code).strip()

            ET.SubElement(
                card,
                "Name"
            ).text = str(
                name or ""
            ).strip().upper()

            ET.SubElement(
                card,
                "SurName"
            ).text = str(
                surname or ""
            ).strip().upper()

            # Seçilen tarih aralığının gün sayısı
            ET.SubElement(
                card,
                "SSKDays"
            ).text = str(selected_day_count)

            ET.SubElement(
                card,
                "TaxDays"
            ).text = str(selected_day_count)

            ET.SubElement(
                card,
                "TotDays"
            ).text = str(selected_day_count)

            # Aralık birden fazla ayı kapsayabilir.
            # PeriodNr için başlangıç tarihinin ayı kullanılır.
            ET.SubElement(
                card,
                "PeriodNr"
            ).text = str(start_date.month)

            ET.SubElement(
                card,
                "ResDevSGKDay"
            ).text = str(selected_day_count)

            ET.SubElement(
                card,
                "ResDevTaxDay"
            ).text = str(selected_day_count)

            # --------------------------------
            # Çalışılan gün ve saat
            # --------------------------------
            worked_line = ET.SubElement(
                card,
                "PNTLINE"
            )

            ET.SubElement(
                worked_line,
                "Typ"
            ).text = "1"

            ET.SubElement(
                worked_line,
                "Nr"
            ).text = "1"

            ET.SubElement(
                worked_line,
                "Lnday"
            ).text = str(worked_days)

            ET.SubElement(
                worked_line,
                "Lnhour"
            ).text = str(total_hours)

            # --------------------------------
            # Çalışılmayan gün
            # --------------------------------
            non_worked_line = ET.SubElement(
                card,
                "PNTLINE"
            )

            ET.SubElement(
                non_worked_line,
                "Typ"
            ).text = "1"

            ET.SubElement(
                non_worked_line,
                "Nr"
            ).text = "2"

            ET.SubElement(
                non_worked_line,
                "Lnday"
            ).text = str(non_worked_days)

            ET.SubElement(
                non_worked_line,
                "Lnhour"
            ).text = "0"

        # XML byte çıktısı
        xml_bytes = ET.tostring(
            root,
            encoding="utf-8",
            xml_declaration=True
        )

        filename = (
            f"PDKS_{branch_code}_"
            f"{start_date.strftime('%Y-%m-%d')}_"
            f"{end_date.strftime('%Y-%m-%d')}.xml"
        )

        return Response(
            content=xml_bytes,
            media_type="application/xml",
            headers={
                "Content-Disposition":
                    f'attachment; filename="{filename}"'
            }
        )

    except Exception as e:
        return {
            "status": "error",
            "message": (
                "XML oluşturulamadı: "
                f"{str(e)}"
            )
        }

    finally:
        if conn:
            conn.close()

@app.get("/branches")
def get_branches():
    conn = get_connection()
    cursor = conn.cursor()

    cursor.execute("""
        SELECT
            Id,
            BranchCode,
            BranchName
        FROM Branches
        ORDER BY BranchName
    """)

    branches = []

    for row in cursor.fetchall():
        branches.append({
            "id": row[0],
            "code": row[1].strip(),
            "name": row[2]
        })

    conn.close()

    return {
        "status": "success",
        "branches": branches
    }            

@app.get("/admin/attendance-movements")
def get_all_attendance_movements(
    start_date: Optional[date] = None,
    end_date: Optional[date] = None,
    branch_code: Optional[str] = None,
    movement_type: Optional[str] = None,
    search: Optional[str] = None
):
    conn = None

    try:
        conn = get_connection()
        cursor = conn.cursor()

        query = """
            SELECT
                A.Id,
                U.Ad,
                U.Soyad,
                U.TCKimlikNo,
                B.BranchName,
                B.BranchCode,
                A.MovementType,
                A.MovementTime,
                A.WorkDate
            FROM AttendanceMovements A
            INNER JOIN Users U
                ON U.Id = A.UserId
            LEFT JOIN Branches B
                ON B.Id = A.BranchId
            WHERE 1 = 1
        """

        params = []

        if start_date:
            query += " AND A.WorkDate >= ?"
            params.append(start_date)

        if end_date:
            query += " AND A.WorkDate <= ?"
            params.append(end_date)

        if branch_code and branch_code.upper() != "ALL":
            query += " AND RTRIM(B.BranchCode) = ?"
            params.append(branch_code.strip().upper())

        if movement_type and movement_type.upper() != "ALL":
            query += " AND A.MovementType = ?"
            params.append(movement_type)

        if search and search.strip():
            query += """
                AND (
                    U.Ad LIKE ?
                    OR U.Soyad LIKE ?
                    OR U.TCKimlikNo LIKE ?
                    OR CONCAT(U.Ad, ' ', U.Soyad) LIKE ?
                )
            """

            search_value = f"%{search.strip()}%"

            params.extend([
                search_value,
                search_value,
                search_value,
                search_value
            ])

        query += " ORDER BY A.MovementTime DESC"

        cursor.execute(query, params)

        records = []

        for row in cursor.fetchall():
            records.append({
                "id": row[0],
                "name": f"{row[1]} {row[2]}",
                "tckn": row[3],
                "branch_name": row[4] or "-",
                "branch_code": (
                    row[5].strip()
                    if row[5]
                    else "-"
                ),
                "movement_type": row[6],
                "movement_time": (
                    row[7].strftime("%d.%m.%Y %H:%M:%S")
                    if row[7]
                    else "-"
                ),
                "work_date": (
                    row[8].strftime("%Y-%m-%d")
                    if row[8]
                    else "-"
                )
            })

        return {
            "status": "success",
            "records": records
        }

    except Exception as e:
        return {
            "status": "error",
            "message": f"Hareketler alınamadı: {str(e)}"
        }

    finally:
        if conn:
            conn.close()
@app.post("/admin/holidays")
def create_holiday(data: HolidayRequest):
    conn = None

    try:
        conn = get_connection()
        cursor = conn.cursor()

        holiday_name = data.holiday_name.strip()

        if not holiday_name:
            return {
                "status": "error",
                "message": "Tatil adı boş bırakılamaz."
            }

        cursor.execute("""
           SELECT Id
           FROM Holidays
           WHERE HolidayDate = ?
""", (
           data.holiday_date,
))

        if cursor.fetchone():
            return {
                "status": "error",
                "message": "Bu tarih ve şube için tatil kaydı zaten var."
            }

        cursor.execute("""
            INSERT INTO Holidays (
              HolidayDate,
              HolidayName,
              HolidayType,
              IsHalfDay,
              BranchId
    )
          VALUES (?, ?, ?, ?, ?)
""", (
          data.holiday_date,
          holiday_name,
          "Holiday",
          1 if data.is_half_day else 0,
          None
))

        conn.commit()

        return {
            "status": "success",
            "message": "Tatil günü kaydedildi."
        }

    except Exception as e:
        if conn:
            conn.rollback()

        return {
            "status": "error",
            "message": f"Tatil kaydedilemedi: {str(e)}"
        }

    finally:
        if conn:
            conn.close()

@app.get("/admin/holidays")
def get_holidays():
    conn = None

    try:
        conn = get_connection()
        cursor = conn.cursor()

        cursor.execute("""
          SELECT
            H.Id,
            H.HolidayDate,
            H.HolidayName,
            H.IsHalfDay
          FROM Holidays H
          ORDER BY H.HolidayDate DESC
""")

        holidays = []

        for row in cursor.fetchall():
            holidays.append({
                "id": row[0],
                "holiday_date": (
                    row[1].strftime("%Y-%m-%d")
                    if row[1]
                    else ""
                ),
                "holiday_name": row[2] or "",
                "is_half_day": bool(row[3])
            })

        return {
            "status": "success",
            "holidays": holidays
        }

    except Exception as e:
        return {
            "status": "error",
            "message": f"Tatil günleri alınamadı: {str(e)}"
        }

    finally:
        if conn:
            conn.close()

@app.delete("/admin/holidays/{holiday_id}")
def delete_holiday(holiday_id: int):
    conn = None

    try:
        conn = get_connection()
        cursor = conn.cursor()

        cursor.execute("""
            DELETE FROM Holidays
            WHERE Id = ?
        """, (holiday_id,))

        if cursor.rowcount == 0:
            return {
                "status": "error",
                "message": "Tatil kaydı bulunamadı."
            }

        conn.commit()

        return {
            "status": "success",
            "message": "Tatil kaydı silindi."
        }

    except Exception as e:
        if conn:
            conn.rollback()

        return {
            "status": "error",
            "message": f"Tatil silinemedi: {str(e)}"
        }

    finally:
        if conn:
            conn.close()            

def get_employee_schedule(cursor, user_id, work_date):
    weekday_columns = [
        "Monday",
        "Tuesday",
        "Wednesday",
        "Thursday",
        "Friday",
        "Saturday",
        "Sunday",
    ]

    weekday_column = weekday_columns[work_date.weekday()]

    # 1. Geçici çalışma planı
    cursor.execute(
        """
        SELECT TOP 1
            Id,
            StartTime,
            EndTime,
            BreakMinutes,
            IsWorkingDay,
            Description
        FROM EmployeeWorkSchedules
        WHERE UserId = ?
          AND ? BETWEEN StartDate AND EndDate
          AND IsActive = 1
        ORDER BY Id DESC
        """,
        (
            user_id,
            work_date,
        ),
    )

    temporary_schedule = cursor.fetchone()

    if temporary_schedule:
        return {
            "source": "temporary",
            "schedule_id": temporary_schedule[0],
            "start_time": temporary_schedule[1],
            "end_time": temporary_schedule[2],
            "break_minutes": temporary_schedule[3],
            "is_working_day": bool(temporary_schedule[4]),
            "description": temporary_schedule[5],
        }

    # 2. Varsayılan çalışma planı
    query = f"""
        SELECT TOP 1
            Id,
            StartTime,
            EndTime,
            BreakMinutes,
            {weekday_column}
        FROM EmployeeDefaultSchedules
        WHERE UserId = ?
          AND IsActive = 1
        ORDER BY Id DESC
    """

    cursor.execute(query, (user_id,))

    default_schedule = cursor.fetchone()

    if default_schedule:
        return {
            "source": "default",
            "schedule_id": default_schedule[0],
            "start_time": default_schedule[1],
            "end_time": default_schedule[2],
            "break_minutes": default_schedule[3],
            "is_working_day": bool(default_schedule[4]),
            "description": "Varsayılan çalışma planı",
        }

    return None

def check_attendance_against_schedule(
    cursor,
    user_id: int,
    work_date: date,
    attendance_id: int,
    tolerance_minutes: int = 15,
):
    schedule = get_employee_schedule(
        cursor,
        user_id,
        work_date,
    )

    # Çalışma planı bulunamadıysa kontrol yapma
    if not schedule:
        print(
            f"Vardiya bulunamadı: "
            f"user_id={user_id}, work_date={work_date}"
        )
        return

    # Çalışma günü değilse inceleme kaydını temizle
    if not schedule["is_working_day"]:
        cursor.execute(
            """
            UPDATE AttendanceLogs
            SET NeedHRReview = 0
            WHERE Id = ?
            """,
            (attendance_id,),
        )

        print(
            f"Çalışma günü değil. "
            f"NeedHRReview temizlendi: attendance_id={attendance_id}"
        )
        return

    cursor.execute(
        """
        SELECT
            FirstCheckIn,
            LastCheckOut
        FROM AttendanceLogs
        WHERE Id = ?
        """,
        (attendance_id,),
    )

    attendance = cursor.fetchone()

    if not attendance:
        print(
            f"Attendance kaydı bulunamadı: "
            f"attendance_id={attendance_id}"
        )
        return

    first_check_in = attendance[0]
    last_check_out = attendance[1]

    planned_start = schedule["start_time"]
    planned_end = schedule["end_time"]

    need_hr_review = False

    # ---------------------------------
    # Geç giriş kontrolü
    # ---------------------------------
    if first_check_in is None:
        need_hr_review = True

        print(
            "Giriş yapılmadığı için incelemeye düşürüldü:",
            attendance_id,
        )

    elif planned_start is not None:
        planned_start_datetime = datetime.combine(
            work_date,
            planned_start,
        )

        latest_allowed_check_in = (
            planned_start_datetime
            + timedelta(minutes=tolerance_minutes)
        )

        print("İlk giriş:", first_check_in)
        print("Planlanan giriş:", planned_start_datetime)
        print("Son izin verilen giriş:", latest_allowed_check_in)

        if first_check_in > latest_allowed_check_in:
            need_hr_review = True

            late_minutes = int(
                (
                    first_check_in
                    - planned_start_datetime
                ).total_seconds()
                // 60
            )

            print(
                f"GEÇ GİRİŞ TESPİT EDİLDİ: "
                f"{late_minutes} dakika geç"
            )

    # ---------------------------------
    # Erken çıkış kontrolü
    # ---------------------------------
    if (
        first_check_in is not None
        and last_check_out is not None
        and planned_end is not None
    ):
        planned_end_datetime = datetime.combine(
            work_date,
            planned_end,
        )

        earliest_allowed_check_out = (
            planned_end_datetime
            - timedelta(minutes=tolerance_minutes)
        )

        print("Son çıkış:", last_check_out)
        print("Planlanan çıkış:", planned_end_datetime)
        print(
            "En erken izin verilen çıkış:",
            earliest_allowed_check_out,
        )

        if last_check_out < earliest_allowed_check_out:
            need_hr_review = True

            early_leave_minutes = int(
                (
                    planned_end_datetime
                    - last_check_out
                ).total_seconds()
                // 60
            )

            print(
                f"ERKEN ÇIKIŞ TESPİT EDİLDİ: "
                f"{early_leave_minutes} dakika erken"
            )

    cursor.execute(
        """
        UPDATE AttendanceLogs
        SET NeedHRReview = ?
        WHERE Id = ?
        """,
        (
            1 if need_hr_review else 0,
            attendance_id,
        ),
    )

    print(
        "Kontrol tamamlandı:",
        {
            "attendance_id": attendance_id,
            "need_hr_review": need_hr_review,
        },
    )
@app.get("/schedule/effective/{user_id}")
def get_effective_schedule(
    user_id: int,
    work_date: date,
):
    conn = get_connection()
    cursor = conn.cursor()

    try:
        schedule = get_employee_schedule(
            cursor=cursor,
            user_id=user_id,
            work_date=work_date,
        )

        if not schedule:
            return {
                "status": "error",
                "message": "Çalışan için çalışma planı bulunamadı.",
            }

        return {
            "status": "success",
            "data": {
                "user_id": user_id,
                "work_date": work_date.isoformat(),
                "source": schedule["source"],
                "schedule_id": schedule["schedule_id"],
                "start_time": (
                    schedule["start_time"].strftime("%H:%M")
                    if schedule["start_time"]
                    else None
                ),
                "end_time": (
                    schedule["end_time"].strftime("%H:%M")
                    if schedule["end_time"]
                    else None
                ),
                "break_minutes": schedule["break_minutes"],
                "description": schedule["description"],
                "is_working_day": schedule["is_working_day"],
            },
        }

    except Exception as exc:
        return {
            "status": "error",
            "message": f"Çalışma planı alınamadı: {str(exc)}",
        }

    finally:
        conn.close()            

@app.get("/manager/branch-movements/{manager_id}")
def get_manager_branch_movements(manager_id: int):
    conn = get_connection()
    cursor = conn.cursor()

    try:
        # Müdürün şubesini bul
        cursor.execute(
            """
            SELECT BranchId
            FROM Users
            WHERE Id = ?
              AND Aktif = 1
            """,
            (manager_id,),
        )

        manager = cursor.fetchone()

        if not manager:
            return {
                "status": "error",
                "message": "Müdür bulunamadı"
            }

        branch_id = manager[0]

        if branch_id is None:
            return {
                "status": "error",
                "message": "Müdürün şubesi tanımlı değil"
            }

        # Şubeye ait bugünkü hareketleri getir
        cursor.execute(
            """
            SELECT TOP 100
                AM.Id,
                AM.UserId,
                U.Ad,
                U.Soyad,
                AM.MovementType,
                AM.MovementTime,
                AM.WorkDate,
                AM.BranchId
            FROM AttendanceMovements AM
            INNER JOIN Users U
                ON U.Id = AM.UserId
            WHERE AM.BranchId = ?
              AND AM.WorkDate = CAST(GETDATE() AS DATE)
            ORDER BY AM.MovementTime DESC
            """,
            (branch_id,),
        )

        rows = cursor.fetchall()

        movements = []

        for row in rows:
            movement_type = row[4]

            movements.append({
                "id": row[0],
                "userId": row[1],
                "name": f"{row[2]} {row[3]}",
                "movementType": movement_type,
                "movementText": (
                    "Giriş"
                    if movement_type == "CheckIn"
                    else "Çıkış"
                ),
                "movementTime": (
                    row[5].strftime("%H:%M:%S")
                    if row[5]
                    else None
                ),
                "workDate": (
                    row[6].strftime("%Y-%m-%d")
                    if row[6]
                    else None
                ),
                "branchId": row[7],
            })

        return {
            "status": "success",
            "branchId": branch_id,
            "count": len(movements),
            "movements": movements,
        }

    except Exception as e:
        return {
            "status": "error",
            "message": f"Hareketler alınamadı: {str(e)}"
        }

    finally:
        conn.close()

@app.get("/schedule/list")
def get_assigned_schedules(
    user_id: int,
    branch_id: int | None = None
):
    conn = get_connection()
    cursor = conn.cursor()

    try:
        # İşlemi yapan kullanıcının rolü ve şubesi
        cursor.execute("""
            SELECT Role, BranchId
            FROM Users
            WHERE Id = ?
              AND Aktif = 1
        """, (user_id,))

        requester = cursor.fetchone()

        if not requester:
            return {
                "status": "error",
                "message": "Kullanıcı bulunamadı."
            }

        role = str(requester[0] or "").strip().lower()
        requester_branch_id = requester[1]

        allowed_roles = [
            "admin",
            "hr",
            "ik",
            "manager",
            "branchmanager",
            "branch manager"
        ]

        if role not in allowed_roles:
            return {
                "status": "error",
                "message": "Vardiyaları görüntüleme yetkiniz yok."
            }

        query = """
            SELECT
                EWS.Id,
                EWS.UserId,
                U.Ad,
                U.Soyad,
                U.BranchId,
                B.BranchName,
                EWS.StartDate,
                EWS.EndDate,
                EWS.StartTime,
                EWS.EndTime,
                EWS.BreakMinutes,
                EWS.Description,
                EWS.IsActive
            FROM EmployeeWorkSchedules EWS
            INNER JOIN Users U
                ON U.Id = EWS.UserId
            LEFT JOIN Branches B
                ON B.Id = U.BranchId
            WHERE U.Aktif = 1
        """

        params = []

        # Şube müdürü yalnızca kendi şubesini görür
        manager_roles = [
            "manager",
            "branchmanager",
            "branch manager"
        ]

        if role in manager_roles:
            query += " AND U.BranchId = ?"
            params.append(requester_branch_id)

        # Admin ve İK şube filtresi kullanabilir
        elif branch_id is not None:
            query += " AND U.BranchId = ?"
            params.append(branch_id)

        query += """
            ORDER BY
                EWS.StartDate DESC,
                EWS.Id DESC
        """

        cursor.execute(query, tuple(params))
        rows = cursor.fetchall()

        schedules = []

        for row in rows:
            start_date = row[6]
            end_date = row[7]
            start_time = row[8]
            end_time = row[9]

            schedules.append({
                "id": row[0],
                "employee_id": row[1],
                "employee_name": (
                    f"{row[2] or ''} {row[3] or ''}"
                ).strip(),
                "branch_id": row[4],
                "branch_name": row[5] or "-",
                "start_date": (
                    start_date.isoformat()
                    if start_date is not None
                    else None
                ),
                "end_date": (
                    end_date.isoformat()
                    if end_date is not None
                    else None
                ),
                "start_time": (
                    str(start_time)[:5]
                    if start_time is not None
                    else "-"
                ),
                "end_time": (
                    str(end_time)[:5]
                    if end_time is not None
                    else "-"
                ),
                "break_minutes": row[10] or 0,
                "description": row[11] or "",
                "is_active": bool(row[12])
            })

        return {
            "status": "success",
            "schedules": schedules
        }

    except Exception as e:
        return {
            "status": "error",
            "message": f"Vardiyalar alınamadı: {str(e)}"
        }

    finally:
        conn.close()        

@app.put("/schedule/{schedule_id}")
def update_assigned_schedule(
    schedule_id: int,
    data: UpdateAssignedScheduleRequest
):
    conn = get_connection()
    cursor = conn.cursor()

    try:
        cursor.execute("""
            SELECT Role, BranchId
            FROM Users
            WHERE Id = ?
              AND Aktif = 1
        """, (data.user_id,))

        requester = cursor.fetchone()

        if not requester:
            return {
                "status": "error",
                "message": "İşlemi yapan kullanıcı bulunamadı."
            }

        role = str(requester[0] or "").strip().lower()
        requester_branch_id = requester[1]

        allowed_roles = [
            "admin",
            "hr",
            "ik",
            "manager",
            "branchmanager",
            "branch manager"
        ]

        if role not in allowed_roles:
            return {
                "status": "error",
                "message": "Vardiya düzenleme yetkiniz yok."
            }

        try:
            start_date = datetime.strptime(
                data.start_date,
                "%Y-%m-%d"
            ).date()

            end_date = datetime.strptime(
                data.end_date,
                "%Y-%m-%d"
            ).date()

            start_time = datetime.strptime(
                data.start_time[:5],
                "%H:%M"
            ).time()

            end_time = datetime.strptime(
                data.end_time[:5],
                "%H:%M"
            ).time()

        except ValueError:
            return {
                "status": "error",
                "message": "Tarih veya saat formatı geçersiz."
            }

        today = date.today()

        if start_date < today:
            return {
                "status": "error",
                "message": "Vardiya başlangıç tarihi geçmiş bir tarih olamaz."
            }

        if end_date < start_date:
            return {
                "status": "error",
                "message": "Bitiş tarihi başlangıç tarihinden önce olamaz."
            }

        if data.break_minutes < 0:
            return {
                "status": "error",
                "message": "Mola süresi negatif olamaz."
            }

        cursor.execute("""
            SELECT
                EWS.Id,
                EWS.UserId,
                EWS.StartDate,
                EWS.EndDate,
                U.BranchId
            FROM EmployeeWorkSchedules EWS
            INNER JOIN Users U
                ON U.Id = EWS.UserId
            WHERE EWS.Id = ?
        """, (schedule_id,))

        schedule = cursor.fetchone()

        if not schedule:
            return {
                "status": "error",
                "message": "Vardiya bulunamadı."
            }

        employee_id = schedule[1]
        current_start_date = schedule[2]
        current_end_date = schedule[3]
        employee_branch_id = schedule[4]

        if current_end_date < today:
            return {
                "status": "error",
                "message": "Geçmiş vardiyalar düzenlenemez."
            }

        manager_roles = [
            "manager",
            "branchmanager",
            "branch manager"
        ]

        if (
            role in manager_roles and
            employee_branch_id != requester_branch_id
        ):
            return {
                "status": "error",
                "message": "Başka şubenin vardiyasını düzenleyemezsiniz."
            }

        cursor.execute("""
            SELECT TOP 1 Id
            FROM EmployeeWorkSchedules
            WHERE UserId = ?
              AND Id <> ?
              AND IsActive = 1
              AND StartDate <= ?
              AND EndDate >= ?
        """, (
            employee_id,
            schedule_id,
            end_date,
            start_date
        ))

        overlapping = cursor.fetchone()

        if overlapping and data.is_active:
            return {
                "status": "error",
                "message": (
                    "Seçilen tarih aralığıyla çakışan "
                    "başka bir vardiya bulunuyor."
                )
            }

        cursor.execute("""
            UPDATE EmployeeWorkSchedules
            SET
                StartDate = ?,
                EndDate = ?,
                StartTime = ?,
                EndTime = ?,
                BreakMinutes = ?,
                Description = ?,
                IsActive = ?
            WHERE Id = ?
        """, (
            start_date,
            end_date,
            start_time,
            end_time,
            data.break_minutes,
            data.description or "",
            1 if data.is_active else 0,
            schedule_id
        ))

        conn.commit()

        return {
            "status": "success",
            "message": "Vardiya başarıyla güncellendi."
        }

    except Exception as e:
        conn.rollback()

        return {
            "status": "error",
            "message": f"Vardiya güncellenemedi: {str(e)}"
        }

    finally:
        conn.close()


class DeactivateScheduleRequest(BaseModel):
    user_id: int


@app.patch("/schedule/{schedule_id}/deactivate")
def deactivate_assigned_schedule(
    schedule_id: int,
    data: DeactivateScheduleRequest
):
    conn = get_connection()
    cursor = conn.cursor()

    try:
        cursor.execute("""
            SELECT Role, BranchId
            FROM Users
            WHERE Id = ?
              AND Aktif = 1
        """, (data.user_id,))

        requester = cursor.fetchone()

        if not requester:
            return {
                "status": "error",
                "message": "Kullanıcı bulunamadı."
            }

        role = str(requester[0] or "").strip().lower()
        requester_branch_id = requester[1]

        allowed_roles = [
            "admin",
            "hr",
            "ik",
            "manager",
            "branchmanager",
            "branch manager"
        ]

        if role not in allowed_roles:
            return {
                "status": "error",
                "message": "Vardiyayı pasif yapma yetkiniz yok."
            }

        cursor.execute("""
            SELECT
                EWS.Id,
                EWS.EndDate,
                U.BranchId
            FROM EmployeeWorkSchedules EWS
            INNER JOIN Users U
                ON U.Id = EWS.UserId
            WHERE EWS.Id = ?
        """, (schedule_id,))

        schedule = cursor.fetchone()

        if not schedule:
            return {
                "status": "error",
                "message": "Vardiya bulunamadı."
            }

        current_end_date = schedule[1]
        employee_branch_id = schedule[2]

        if current_end_date < date.today():
            return {
                "status": "error",
                "message": "Geçmiş vardiyalar değiştirilemez."
            }

        manager_roles = [
            "manager",
            "branchmanager",
            "branch manager"
        ]

        if (
            role in manager_roles and
            employee_branch_id != requester_branch_id
        ):
            return {
                "status": "error",
                "message": "Başka şubenin vardiyasını değiştiremezsiniz."
            }

        cursor.execute("""
            UPDATE EmployeeWorkSchedules
            SET IsActive = 0
            WHERE Id = ?
        """, (schedule_id,))

        conn.commit()

        return {
            "status": "success",
            "message": "Vardiya pasif duruma getirildi."
        }

    except Exception as e:
        conn.rollback()

        return {
            "status": "error",
            "message": f"Vardiya pasif yapılamadı: {str(e)}"
        }

    finally:
        conn.close()