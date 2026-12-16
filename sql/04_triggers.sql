-- sql/04_triggers.sql
-- Denetim tetikleyicileri: Forms ve Submissions üzerindeki her değişiklik AuditLogs'a yazılır (DBR-11).
-- Yalnızca Node 1'de çalıştırılır (scripts/replication_setup.sh); Node 2'ye replike olur. Tekrar çalıştırılabilir.
--
-- İşlemi yapan: uygulama her yazmadan önce SET @app_user_id = <kullanıcı> çalıştırır.
-- Değer yoksa (uygulama dışından yazma) formun sahibi yazılır.
-- binlog_format=ROW olduğu için tetikleyici yalnızca yazmanın yapıldığı node'da çalışır; oluşan AuditLogs
-- satırı diğer node'a veri olarak gider, kayıt iki kez oluşmaz.

USE formdb;

DROP TRIGGER IF EXISTS trg_forms_after_insert;
DROP TRIGGER IF EXISTS trg_forms_after_update;
DROP TRIGGER IF EXISTS trg_forms_before_delete;
DROP TRIGGER IF EXISTS trg_submissions_after_insert;
DROP TRIGGER IF EXISTS trg_submissions_after_update;
DROP TRIGGER IF EXISTS trg_submissions_after_delete;

DELIMITER //

CREATE TRIGGER trg_forms_after_insert AFTER INSERT ON Forms
FOR EACH ROW
BEGIN
  INSERT INTO AuditLogs (user_id, action_type, detail)
  VALUES (COALESCE(@app_user_id, NEW.user_id), 'form_insert',
          CONCAT('Form #', NEW.form_id, ' "', NEW.title, '" (', NEW.status, ')'));
END//

-- Yalnızca gerçekten değişen alanlar yazılır; hiçbir şey değişmediyse kayıt oluşmaz
CREATE TRIGGER trg_forms_after_update AFTER UPDATE ON Forms
FOR EACH ROW
BEGIN
  DECLARE v_changes VARCHAR(600);
  SET v_changes = CONCAT_WS(', ',
    IF(BINARY OLD.title <> BINARY NEW.title, CONCAT('başlık: "', OLD.title, '" -> "', NEW.title, '"'), NULL),
    IF(OLD.status <> NEW.status, CONCAT('durum: ', OLD.status, ' -> ', NEW.status), NULL),
    IF(OLD.user_id <> NEW.user_id, CONCAT('sahip: #', OLD.user_id, ' -> #', NEW.user_id), NULL));
  IF v_changes <> '' THEN
    INSERT INTO AuditLogs (user_id, action_type, detail)
    VALUES (COALESCE(@app_user_id, NEW.user_id), 'form_update', CONCAT('Form #', NEW.form_id, ' ', v_changes));
  END IF;
END//

-- BEFORE: ON DELETE CASCADE ile silinen gönderimler Submissions tetikleyicisini çalıştırmaz,
-- bu yüzden kaç gönderimin silineceği burada, henüz dururlarken sayılır
CREATE TRIGGER trg_forms_before_delete BEFORE DELETE ON Forms
FOR EACH ROW
BEGIN
  DECLARE v_submissions INT;
  SELECT COUNT(*) INTO v_submissions FROM Submissions WHERE form_id = OLD.form_id;
  INSERT INTO AuditLogs (user_id, action_type, detail)
  VALUES (COALESCE(@app_user_id, OLD.user_id), 'form_delete',
          CONCAT('Form #', OLD.form_id, ' "', OLD.title, '", birlikte silinen gönderim: ', v_submissions));
END//

CREATE TRIGGER trg_submissions_after_insert AFTER INSERT ON Submissions
FOR EACH ROW
BEGIN
  INSERT INTO AuditLogs (user_id, action_type, detail)
  SELECT COALESCE(@app_user_id, f.user_id), 'submission_insert',
         CONCAT('Gönderim #', NEW.submission_id, ' (', NEW.status, '), form #', NEW.form_id)
  FROM Forms f WHERE f.form_id = NEW.form_id;
END//

CREATE TRIGGER trg_submissions_after_update AFTER UPDATE ON Submissions
FOR EACH ROW
BEGIN
  IF OLD.status <> NEW.status THEN
    INSERT INTO AuditLogs (user_id, action_type, detail)
    SELECT COALESCE(@app_user_id, f.user_id), 'submission_update',
           CONCAT('Gönderim #', NEW.submission_id, ' durum: ', OLD.status, ' -> ', NEW.status)
    FROM Forms f WHERE f.form_id = NEW.form_id;
  END IF;
END//

CREATE TRIGGER trg_submissions_after_delete AFTER DELETE ON Submissions
FOR EACH ROW
BEGIN
  INSERT INTO AuditLogs (user_id, action_type, detail)
  SELECT COALESCE(@app_user_id, f.user_id), 'submission_delete',
         CONCAT('Gönderim #', OLD.submission_id, ' (', OLD.status, '), form #', OLD.form_id)
  FROM Forms f WHERE f.form_id = OLD.form_id;
END//

DELIMITER ;
