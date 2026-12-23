# Seguridad Oracle

Esta carpeta conserva la configuración y las comprobaciones administrativas. No
se ejecuta completa por orden alfabético: hay scripts de instalación, consultas,
pruebas y reversión. Siempre trabajar en FREEPDB1, con la cuenta indicada. En una
base ya configurada, primero consultar su estado; los instaladores se detienen si
sus perfiles, roles o políticas ya existen.

| Archivo | Cuenta | Propósito |
|---|---|---|
| `09_auditar_permisos.sql` | SYSDBA | Inventario de cuentas, perfiles y permisos antes de cambios. |
| `10_preparar_roles_perfiles.sql` | SYSDBA | Crear tres roles técnicos y asignar perfiles a FUEL_APP/FUEL_WEB. |
| `11_migrar_permisos_roles.sql` | FUEL_APP | Aplicar el contrato de permisos a roles y retirar los directos cubiertos. |
| `13_pruebas_permisos.sql` | FUEL_WEB | Probar operaciones permitidas y rechazo de DELETE sin insertar datos. |
| `14_diagnosticar_auditoria.sql` | SYSDBA | Comprobar disponibilidad y estado de Unified Auditing. |
| `15_configurar_auditoria_unificada.sql` | SYSDBA o AUDIT_ADMIN | Crear y habilitar las tres políticas del proyecto una vez. |
| `16_consultar_auditoria_unificada.sql` | SYSDBA o AUDIT_VIEWER | Consultar políticas y eventos; no dar estos roles al backend. |
| `17_verificar_privilegios_operativos.sql` | SYSDBA | Verificar que cuentas operativas no hereden DBA ni administración de auditoría. |
| `18_probar_inmutabilidad_auditoria.sql` | FUEL_WEB | Comprobar rechazo de modificaciones al historial. |
| `19_diagnostico_operativo_lectura.sql` | SYSDBA | Sesiones, estadísticas y evidencias operativas. |
| `12_revertir_seguridad.sql` | SYSDBA | Reversión administrativa planificada; no pertenece a la instalación normal. |

Ejemplo de conexión en la VM:

```bash
docker compose exec oracle sqlplus -L / as sysdba
```

```sql
ALTER SESSION SET CONTAINER=FREEPDB1;
@/workspace/sql/seguridad/09_auditar_permisos.sql
```

Para una instalación nueva, revisar el inventario y conservar los perfiles
originales antes de 10; después cambiar de sesión a FUEL_APP para 11 y a FUEL_WEB
para 13. Para auditoría, revisar 14 antes de instalar 15 y consultar los resultados
con 16 y 17. Verificar también con `python -m web.run check` y un flujo web completo.

Los perfiles conservados del proyecto no limitan fallos de conexión Oracle ni
caducan la contraseña, para evitar bloqueos del pool de la demostración. Eso no
equivale a una política de producción. Los registros de acceso web, la auditoría
funcional y la auditoría unificada de Oracle son mecanismos distintos.
