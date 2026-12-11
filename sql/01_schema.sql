-- sql/01_schema.sql
-- Uygulama veritabanı: formdb  (.env / .env.example içinde APP_DB=formdb olmalı)
-- Yalnızca Node 1'de (yazıcı) çalıştırılır; GTID replikasyonu ile Node 2'ye akar.
-- Tekrar çalıştırılabilir (IF NOT EXISTS).

CREATE DATABASE IF NOT EXISTS formdb
  CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- sysbench performans testi için (app_rw bu veritabanında tüm yetkilere sahip olacak)
CREATE DATABASE IF NOT EXISTS sbtest
  CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

USE formdb;

-- NOT: Tablo adları Linux'ta büyük/küçük harf duyarlıdır, aynen bu yazımla kullanın.

CREATE TABLE IF NOT EXISTS Users (
  user_id     BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  full_name   VARCHAR(100)    NOT NULL,
  email       VARCHAR(255)    NOT NULL,
  created_at  TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (user_id),
  UNIQUE KEY uq_users_email (email)          -- tekrar eden e-posta: hata 1062
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS Forms (
  form_id        BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_user_id  BIGINT UNSIGNED NOT NULL,
  title          VARCHAR(200)    NOT NULL,
  description    TEXT            NULL,
  created_at     TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (form_id),
  KEY idx_forms_owner (owner_user_id),
  CONSTRAINT fk_forms_owner FOREIGN KEY (owner_user_id)
    REFERENCES Users (user_id)               -- olmayan kullanıcı: 1452, formu olan kullanıcıyı silme: 1451
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS Submissions (
  submission_id  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  form_id        BIGINT UNSIGNED NOT NULL,
  user_id        BIGINT UNSIGNED NOT NULL,
  submitted_at   TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (submission_id),
  KEY idx_sub_form (form_id),
  KEY idx_sub_user (user_id),
  CONSTRAINT fk_sub_form FOREIGN KEY (form_id) REFERENCES Forms (form_id),
  CONSTRAINT fk_sub_user FOREIGN KEY (user_id) REFERENCES Users (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS SubmissionAnswers (
  answer_id      BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  submission_id  BIGINT UNSIGNED NOT NULL,
  question_key   VARCHAR(100)    NOT NULL,
  answer_text    TEXT            NULL,
  PRIMARY KEY (answer_id),
  KEY idx_ans_sub (submission_id),
  CONSTRAINT fk_ans_sub FOREIGN KEY (submission_id)
    REFERENCES Submissions (submission_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS AuditLogs (
  log_id      BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id     BIGINT UNSIGNED NULL,
  action      VARCHAR(50)     NOT NULL,
  details     TEXT            NULL,
  created_at  TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (log_id),
  KEY idx_audit_user (user_id),
  CONSTRAINT fk_audit_user FOREIGN KEY (user_id)
    REFERENCES Users (user_id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
