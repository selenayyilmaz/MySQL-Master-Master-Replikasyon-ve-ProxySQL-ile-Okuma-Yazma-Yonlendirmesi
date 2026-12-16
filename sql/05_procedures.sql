-- sql/05_procedures.sql
-- Saklı yordamlar ve hata yönetimi (HANDLER / SIGNAL / RESIGNAL).
-- Yalnızca Node 1'de çalıştırılır (scripts/replication_setup.sh); Node 2'ye replike olur. Tekrar çalıştırılabilir.
--
-- Ortak hata yönetimi:
--   * Transaction'ı yordam açar ve kapatır; herhangi bir hata ROLLBACK ile bütün işlemi geri alır.
--   * İş kuralı ihlali: SIGNAL SQLSTATE '45000' (hata 1644). MESSAGE_TEXT kullanıcıya aynen gösterilir.
--   * Kilit zaman aşımı / deadlock (1205, 1213): anlaşılır bir 1644 mesajına çevrilir.
--   * Diğer hatalar (ör. 1265): RESIGNAL ile özgün koduyla çağırana iletilir.
-- CALL '^SELECT' kuralına uymadığı için ProxySQL yordamları Node 1'e (HG10) gönderir.

USE formdb;

DROP PROCEDURE IF EXISTS sp_submit_form;
DROP PROCEDURE IF EXISTS sp_transfer_forms;

DELIMITER //

-- Bir gönderimi ve bütün cevaplarını tek transaction'da kaydeder.
--   p_answers: [{"field": "Puan", "value": "5"}, ...]
--   Sonuç: tek satır, submission_id
CREATE PROCEDURE sp_submit_form(IN p_form_id INT, IN p_answers JSON)
SQL SECURITY INVOKER
BEGIN
  DECLARE v_status VARCHAR(20);
  DECLARE v_submission_id INT;
  DECLARE lock_timeout CONDITION FOR 1205;
  DECLARE deadlock CONDITION FOR 1213;

  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_status = NULL;
  DECLARE EXIT HANDLER FOR lock_timeout, deadlock
  BEGIN
    ROLLBACK;
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Form şu anda başka bir işlemde kullanılıyor, tekrar deneyin.';
  END;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  -- FOR SHARE: kontrol ile yazma arasında form kapatılamaz; aynı forma eş zamanlı gönderimler beklemez
  SELECT status INTO v_status FROM Forms WHERE form_id = p_form_id FOR SHARE;
  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Form bulunamadı.';
  ELSEIF v_status <> 'yayında' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Yalnızca yayındaki formlara gönderim yapılabilir.';
  END IF;
  IF p_answers IS NULL OR JSON_TYPE(p_answers) <> 'ARRAY' OR JSON_LENGTH(p_answers) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'En az bir alanı doldurun.';
  END IF;

  INSERT INTO Submissions (form_id, status) VALUES (p_form_id, 'tamamlandı');
  SET v_submission_id = LAST_INSERT_ID();

  -- field geniş okunur: 100 karakteri aşan alan adı sessizce NULL olmak yerine 1265 verir
  INSERT INTO SubmissionAnswers (submission_id, field_name, answer_value)
  SELECT v_submission_id, j.field, j.value
  FROM JSON_TABLE(p_answers, '$[*]' COLUMNS (
         ord   FOR ORDINALITY,
         field VARCHAR(1000) PATH '$.field',
         value TEXT          PATH '$.value')) AS j
  ORDER BY j.ord;

  COMMIT;
  SELECT v_submission_id AS submission_id;
END//

-- Bir kullanıcının bütün formlarını başka bir kullanıcıya devreder (formu olan kullanıcı silinemez: 1451).
--   Sonuç: tek satır, transferred (devredilen form sayısı)
CREATE PROCEDURE sp_transfer_forms(IN p_from_user INT, IN p_to_user INT)
SQL SECURITY INVOKER
BEGIN
  DECLARE v_found INT DEFAULT 0;
  DECLARE v_transferred INT DEFAULT 0;
  DECLARE lock_timeout CONDITION FOR 1205;
  DECLARE deadlock CONDITION FOR 1213;

  DECLARE EXIT HANDLER FOR lock_timeout, deadlock
  BEGIN
    ROLLBACK;
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Formlar şu anda başka bir işlemde kullanılıyor, tekrar deneyin.';
  END;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  IF p_from_user = p_to_user THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Formlar aynı kullanıcıya devredilemez.';
  END IF;

  START TRANSACTION;

  SELECT COUNT(*) INTO v_found FROM Users WHERE user_id IN (p_from_user, p_to_user) FOR SHARE;
  IF v_found <> 2 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Kullanıcı bulunamadı.';
  END IF;

  UPDATE Forms SET user_id = p_to_user WHERE user_id = p_from_user;
  SET v_transferred = ROW_COUNT();
  IF v_transferred = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Bu kullanıcının devredilecek formu yok.';
  END IF;

  COMMIT;
  SELECT v_transferred AS transferred;
END//

DELIMITER ;
