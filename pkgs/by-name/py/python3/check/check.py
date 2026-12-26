"""What a build that takes this Python relies on, asked of the installed one."""

import bz2
import contextlib
import ctypes
import datetime
import glob
import hashlib
import importlib.util
import json
import logging
import lzma
import multiprocessing
import os
import shutil
import site
import sqlite3
import ssl
import stat
import struct
import subprocess
import sys
import sysconfig
import tempfile
import time
import venv
import zlib
from compression import zstd


def check(what, holds):
    if not holds:
        sys.exit(f"python3: {what}")


def under(directory, path):
    return os.path.normcase(path).startswith(os.path.normcase(directory) + os.sep)


def run(*command):
    return subprocess.run(command, check=True, capture_output=True, text=True).stdout.strip()


def raises(error, function, *arguments):
    try:
        function(*arguments)
    except error:
        return True
    return False


def file_version(path):
    version = ctypes.windll.version
    data = ctypes.create_string_buffer(version.GetFileVersionInfoSizeW(path, None))
    version.GetFileVersionInfoW(path, 0, len(data), data)
    fixed, size = ctypes.c_void_p(), ctypes.c_uint()
    version.VerQueryValueW(data, "\\", ctypes.byref(fixed), ctypes.byref(size))
    # Two numbers come before it, and each half of it has its higher word last.
    minor, major, last, third = struct.unpack("<4H", ctypes.string_at(fixed.value + 8, 8))
    return major, minor, third, last


def main():
    # The library is found from the program's place, and nothing of the user's or
    # the machine's is on the path.
    check(f"the prefix is {sys.prefix}", under(sys.prefix, sys.executable))
    here = os.path.dirname(os.path.abspath(__file__))
    given = [here, os.path.abspath(os.environ["PYTHONPATH"])]
    for entry in sys.path:
        check(f"{entry} is on sys.path", entry in given or under(sys.prefix, entry))
    user = site.getusersitepackages()
    check(f"{user}, the user's modules, is there", not os.path.isdir(user))

    # MSYSTEM, which package.nix sets, changes nothing.
    check(f"os.sep is {os.sep}", os.sep == "\\")

    # The modules in C, with a library of the set each.  The build goes on without one
    # whose library configure does not find, and then its import fails here.
    text = b"a text to pack" * 100
    for module in (bz2, lzma, zlib, zstd):
        unpacked = module.decompress(module.compress(text))
        check(f"{module.__name__} does not unpack what it packed", unpacked == text)
    with contextlib.closing(sqlite3.connect(":memory:")) as database:
        database.execute("CREATE VIRTUAL TABLE texts USING fts5(line)")
        database.execute("INSERT INTO texts VALUES ('a text to find')")
        found = database.execute("SELECT line FROM texts WHERE texts MATCH 'find'").fetchall()
        check(f"sqlite3 finds {found}", found == [("a text to find",)])
    # configure leaves these two out where it does not find them in the library.
    for name in ("enable_load_extension", "serialize"):
        check(f"sqlite3 has no {name}", hasattr(sqlite3.Connection, name))
    check("OpenSSL is not the set's", ssl.OPENSSL_VERSION.startswith("OpenSSL 3.5."))
    digest = hashlib.new("sha256", b"abc").hexdigest()
    check(f"the SHA-256 of abc is {digest}", digest.startswith("ba7816bf8f01cfea"))
    process = ctypes.windll.kernel32.GetCurrentProcessId()
    check(f"ctypes has {process} for the process", process == os.getpid())
    check("struct packs a number wrongly", struct.pack("<I", 1) == b"\x01\0\0\0")
    value = {"a": [1.5, None]}
    check("json does not read what it wrote", json.loads(json.dumps(value)) == value)

    # Windows reads the version of the DLL from it: its third number is the
    # last of the release's, the level and the serial number.
    level, serial = sys.hexversion >> 4 & 0xF, sys.hexversion & 0xF
    third = sys.version_info.micro * 1000 + level * 10 + serial
    got = file_version(os.path.join(sys.prefix, "bin", "libpython3.14.dll"))
    check(f"the DLL has the version {got}", got == (*sys.version_info[:2], third, sys.api_version))

    # A directive that C does not have is an error, and never an empty text.
    then = (2024, 2, 3, 16, 5, 6, 5, 34, 0)
    for text in ("log-%Q.txt", "%Y %", "%#"):
        check(f"strftime takes {text}", raises(ValueError, time.strftime, text, then))
    check("strftime writes %F %T wrongly", time.strftime("%F %T", then) == "2024-02-03 16:05:06")
    check("strptime reads %r wrongly", time.strptime("04:05:06 PM", "%r")[3:6] == (16, 5, 6))
    text, zone = "2024-02-03 16:05 +0230", datetime.timezone(datetime.timedelta(minutes=150))
    read = datetime.datetime.strptime(text, "%Y-%m-%d %H:%M %z")
    check(f"strptime reads {read}", read == datetime.datetime(2024, 2, 3, 16, 5, tzinfo=zone))
    check("datetime loses %z", read.strftime("%Y-%m-%d %H:%M %z") == text)
    record = logging.makeLogRecord({"msg": "text", "created": 0})
    form = logging.Formatter("%(asctime)s %(message)s", "%d %b %Y %H:%M:%S")
    form.converter = time.gmtime
    check("logging writes no time", form.format(record) == "01 Jan 1970 00:00:00 text")

    # The .pyc of a module is the installed one, and is taken without a look at the
    # source: flags of 1 say that it has the hash and that it is not to be checked.
    with open(json.__spec__.cached, "rb") as compiled:
        magic, flags = compiled.read(4), int.from_bytes(compiled.read(4), "little")
    check("the .pyc is another Python's", magic == importlib.util.MAGIC_NUMBER)
    check(f"the .pyc has the flags {flags}", flags == 1)

    # A module in C that sysconfig's answers built.
    import extension

    check("the module in C adds wrongly", extension.add(2, 3) == 5)
    check("sysconfig has no compiler", sysconfig.get_config_var("CC") == "gcc")

    # Processes started by each of the ways that scripts use.
    python = run(os.path.join(sys.prefix, "bin", "python"), "-c", "import sys; print(sys.prefix)")
    check(f"python.exe has the prefix {python}", python == sys.prefix)
    with multiprocessing.Pool(2) as pool:
        check("a pool gives other answers", pool.map(abs, [-1, -2, -3]) == [1, 2, 3])

    # An environment of its own, which has no pip.  Windows deletes no file that is
    # read-only, as the store makes the programs it is made of.
    for program in glob.glob(os.path.join(os.path.dirname(venv.__file__), "scripts", "nt", "*.exe")):
        os.chmod(program, stat.S_IREAD)
    with tempfile.TemporaryDirectory() as top:
        directory = os.path.join(top, "environment")
        venv.create(directory)
        venv.create(directory, clear=True)
        shutil.rmtree(directory)

    # One whose python runs, in the build's own directory: ARM64 Windows deletes
    # no x64 program for a moment after it has run.
    directory = os.path.abspath("environment")
    venv.create(directory)
    python = os.path.join(directory, "bin", "python")
    prefix = run(python, "-c", "import sys; print(sys.prefix)")
    check(f"the environment's prefix is {prefix}", os.path.samefile(prefix, directory))


if __name__ == "__main__":
    main()
