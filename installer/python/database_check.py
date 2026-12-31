import importlib.util, os, sys
import pymysql
spec = importlib.util.spec_from_file_location('database', '/app/configuration/database.py')
database = importlib.util.module_from_spec(spec)
spec.loader.exec_module(database)
def stop(text):
    print('PROBLEM ' + text); sys.exit(0)
try:
    connection = pymysql.connect(host=os.environ['DB_HOST'], port=int(os.environ['DB_PORT']), user=os.environ['DB_USER'],
        password=os.environ['DB_PASSWORD'], database=os.environ['DB_NAME'], connect_timeout=15, **database.tls_options(os.environ))
except Exception as error:
    code = error.args[0] if error.args else ''
    text = str(error)
    if 'CERTIFICATE' in text.upper(): stop('certificate')
    stop({1045: 'password', 1044: 'rights', 1049: 'missing', 2003: 'unreachable', 2026: 'encryption'}.get(code, text))
with connection.cursor() as cursor:
    cursor.execute('SELECT VERSION()'); print('VERSION ' + cursor.fetchone()[0])
    cursor.execute("SHOW STATUS LIKE 'Ssl_cipher'"); print('ENCRYPTED ' + ('yes' if cursor.fetchone()[1] else 'no'))
    cursor.execute('SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = DATABASE()'); print('TABLES %d' % cursor.fetchone()[0])
    try:
        cursor.execute('CREATE TABLE pennypusher_check (id INT PRIMARY KEY, other INT, INDEX (other))')
        cursor.execute('ALTER TABLE pennypusher_check ADD COLUMN more INT'); cursor.execute('INSERT INTO pennypusher_check VALUES (1, 1, 1)')
        cursor.execute('DELETE FROM pennypusher_check'); cursor.execute('DROP TABLE pennypusher_check')
    except Exception as error:
        stop('rights')
print('FINE')
