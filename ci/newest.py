#!/usr/bin/env python3
#
# newest.py LIST: LIST with the newest firmware of QNAP
#
# LIST is the file "firmware" of a model.  Prints it with the address and the MD5
# of the newest firmware that has the same major version, and says on stderr what
# has changed.  The page for downloads takes its list from the same place.

import json
import re
import sys
import urllib.request

PLACE = 'https://www.qnap.com/api/v1/download/resources?locale_set=en&model_id=%d'
HOST = 'https://download.qnap.com/Storage/'


def version(url):
    """20261202-6.1.0.3696.zip: ((6, 1, 0, 3696), 20261202)"""
    found = re.search(r'_(\d{8})-(\d+(?:\.\d+)+)\.zip$', url)
    if not found:
        return None
    return tuple(int(n) for n in found.group(2).split('.')), int(found.group(1))


def offered(model):
    request = urllib.request.Request(PLACE % int(model),
                                     headers={'User-Agent': 'Mozilla/5.0'})
    with urllib.request.urlopen(request, timeout=60) as answer:
        found = json.loads(answer.read(10000000))
    for item in found['downloads']['firmware']:
        url, md5 = 'https:' + item['links']['global'], item['md5'].lower()
        # it comes from outside and goes into a file that the shell reads
        if (url.startswith(HOST) and re.fullmatch(r'[\w:/.%+-]+', url, re.A)
                and re.fullmatch(r'[0-9a-f]{32}', md5) and version(url)):
            yield version(url), md5, url


def main():
    for line in open(sys.argv[1]):
        name, total, url, model = line.split()
        now = version(url)
        same = [o for o in offered(model) if o[0][0][0] == now[0][0]]
        if not same:
            sys.exit('%s: QNAP has no QTS %d for it' % (name, now[0][0]))
        new = max(same)
        if new[0] > now:
            print('%s: %s is new' % (name, new[2].split('/')[-1]), file=sys.stderr)
            total, url = new[1], new[2]
        print(name, total, url, model)


main()
