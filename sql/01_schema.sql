-- sql/01_schema.sql
-- Uygulama veritabanı: formdb  (.env / .env.example içinde APP_DB=formdb olmalı)
-- Yalnızca Node 1'de (yazıcı) çalıştırılır; GTID replikasyonu ile Node 2'ye akar.
-- Tekrar çalıştırılabilir (IF NOT EXISTS).
-- Tablolar raporun 3.3 (final ER diyagramı) ve 4.2-a bölümüyle birebir aynıdır (DBR-01/02/09/10/12).

CREATE DATABASE IF NOT EXISTS formdb
  CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- sysbench performans testi için (app_rw bu veritabanında tüm yetkilere sahip olacak)
CREATE DATABASE IF NOT EXISTS sbtest
  CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

USE formdb;

-- NOT: Tablo adları Linux'ta büyük/küçük harf duyarlıdır, aynen bu yazımla kullanın.

CREATE TABLE IF NOT EXISTS Users (
  user_id    INT AUTO_INCREMENT PRIMARY KEY,
  full_name  VARCHAR(100) NOT NULL,
  email      VARCHAR(150) NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_users_email (email)                       -- tekrar eden e-posta: hata 1062
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS Forms (
  form_id    INT AUTO_INCREMENT PRIMARY KEY,
  user_id    INT NOT NULL,
  title      VARCHAR(200) NOT NULL,
  status     ENUM('taslak','yayında','kapalı') NOT NULL DEFAULT 'taslak',   -- DBR-10
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_forms_user (user_id),
  KEY idx_forms_status (status),
  CONSTRAINT fk_forms_user FOREIGN KEY (user_id)
    REFERENCES Users(user_id) ON DELETE RESTRICT          -- olmayan kullanıcı: 1452, formu olan kullanıcıyı silme: 1451
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS Submissions (
  submission_id INT AUTO_INCREMENT PRIMARY KEY,
  form_id       INT NOT NULL,
  status        ENUM('beklemede','tamamlandı','iptal') NOT NULL DEFAULT 'beklemede',   -- DBR-10
  submitted_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_sub_form_status (form_id, status),
  KEY idx_sub_time (submitted_at),
  CONSTRAINT fk_sub_form FOREIGN KEY (form_id)
    REFERENCES Forms(form_id) ON DELETE CASCADE          -- form silinince gönderimleri de silinir
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS SubmissionAnswers (
  answer_id     INT AUTO_INCREMENT PRIMARY KEY,
  submission_id INT NOT NULL,
  field_name    VARCHAR(100) NOT NULL,
  answer_value  TEXT,
  KEY idx_ans_sub (submission_id),
  CONSTRAINT fk_ans_sub FOREIGN KEY (submission_id)
    REFERENCES Submissions(submission_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS AuditLogs (
  log_id      INT AUTO_INCREMENT PRIMARY KEY,
  user_id     INT NOT NULL,                              -- işlemi yapan kullanıcı (DBR-11)
  action_type VARCHAR(50) NOT NULL,
  created_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_audit_user_time (user_id, created_at),
  CONSTRAINT fk_audit_user FOREIGN KEY (user_id)
    REFERENCES Users(user_id) ON DELETE RESTRICT          -- denetim kayıtları korunur
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
