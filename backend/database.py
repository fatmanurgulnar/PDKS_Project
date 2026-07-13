import pyodbc

SERVER = "DESKTOP-2S6BAV1"
DATABASE = "pdks"

connection_string = (
    "DRIVER={ODBC Driver 17 for SQL Server};"
    f"SERVER={SERVER};"
    f"DATABASE={DATABASE};"
    "Trusted_Connection=yes;"
)

def get_connection():
    return pyodbc.connect(connection_string)