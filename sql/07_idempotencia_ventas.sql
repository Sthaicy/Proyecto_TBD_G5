-- Ejecutar como FUEL_APP; tambien se incluye en actualizar_base.sql.
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
DECLARE
  n NUMBER;
BEGIN
  SELECT COUNT(*) INTO n FROM user_tab_columns
  WHERE table_name='TRANSACCION' AND column_name='IDEMPOTENCY_KEY';
  IF n=0 THEN
    EXECUTE IMMEDIATE 'ALTER TABLE transaccion ADD (idempotency_key VARCHAR2(32))';
  END IF;

  SELECT COUNT(*) INTO n FROM user_tab_columns
  WHERE table_name='TRANSACCION' AND column_name='IDEMPOTENCY_FINGERPRINT';
  IF n=0 THEN
    EXECUTE IMMEDIATE 'ALTER TABLE transaccion ADD (idempotency_fingerprint VARCHAR2(64))';
  END IF;

  SELECT COUNT(*) INTO n FROM user_constraints
  WHERE table_name='TRANSACCION' AND constraint_name='UK_TX_IDEMPOTENCY';
  IF n=0 THEN
    EXECUTE IMMEDIATE 'ALTER TABLE transaccion ADD CONSTRAINT uk_tx_idempotency UNIQUE (idempotency_key)';
  END IF;

  SELECT COUNT(*) INTO n FROM user_constraints
  WHERE table_name='TRANSACCION' AND constraint_name='CK_TX_IDEMPOTENCY';
  IF n=0 THEN
    EXECUTE IMMEDIATE 'ALTER TABLE transaccion ADD CONSTRAINT ck_tx_idempotency CHECK (
      (idempotency_key IS NULL AND idempotency_fingerprint IS NULL)
      OR (idempotency_key IS NOT NULL AND idempotency_fingerprint IS NOT NULL))';
  END IF;
END;
/
PROMPT Idempotencia de ventas habilitada.
