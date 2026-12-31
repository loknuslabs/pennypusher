"""The same options as the real server's configuration/database.py, for the check of an external database."""

import ssl


def tls_options(environ):
    mode = environ.get('DB_SSL_MODE') or ('verify' if environ.get('DB_SSL_CA') else 'preferred')
    if mode == 'preferred':
        return {}
    context = ssl.create_default_context(cafile=environ.get('DB_SSL_CA') or None)
    context.verify_flags &= ~ssl.VERIFY_X509_STRICT
    if mode == 'required':
        context.check_hostname = False
        context.verify_mode = ssl.CERT_NONE
    return {'ssl': context}
