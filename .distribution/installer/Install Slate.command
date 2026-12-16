#!/bin/sh
cd "$(dirname "$0")" || exit 1
if command -v python3 >/dev/null; then
    python3 install.py
    status=$?
else
    echo "Python 3 is unavailable. Follow README.txt to install both packages in Zeron."
    status=1
fi
printf 'Press Return to close.'
read -r answer
exit "$status"
