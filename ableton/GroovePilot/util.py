"""Helpers shared by the ops."""
import re

try:
    from .english import TEXT
except ImportError:  # tests load the files directly
    from english import TEXT

_lang = ["de"]


def speak(lang):
    _lang[0] = "en" if lang == "en" else "de"


def L(text):
    """The German text, or its English version when the app is set to English."""
    return TEXT.get(text, text) if _lang[0] == "en" else text


class OpError(Exception):
    pass


def norm(s):
    return re.sub(r"[^a-z0-9äöüß]", "", str(s).lower())


def number(text):
    """'1.20 kHz' -> 1200, '250 ms' -> 0.25, '-inf dB' -> -inf, '4.00 : 1' -> 4"""
    t = str(text).strip().lower().replace("−", "-").replace(",", ".")
    m = re.search(r"[-+]?(?:inf|\d+(?:\.\d+)?)", t)
    if not m:
        return None
    v = float(m.group(0))
    unit = t[m.end():].strip()
    if unit.startswith("khz") or re.match(r"k\b", unit):
        v *= 1000.0
    elif unit.startswith("ms"):
        v /= 1000.0
    elif unit.startswith(("µs", "us")):
        v /= 1e6
    return v


def bisect(show, lo, hi, target):
    """Raw value whose display is closest to target; display must be monotonic."""
    a, b = number(show(lo)), number(show(hi))
    if a is None or b is None or a == b:
        return None
    if a > b:
        r = bisect(lambda v: show(lo + hi - v), lo, hi, target)
        return None if r is None else lo + hi - r
    if target < a - 1e-9 or target > b + 1e-9:
        raise OpError(L("Wert außerhalb des Bereichs %s bis %s") % (show(lo), show(hi)))
    for _ in range(40):
        mid = (lo + hi) / 2.0
        v = number(show(mid))
        if v is None:
            return None
        if v < target:
            lo = mid
        else:
            hi = mid
    return hi


def pick(items, name, label, key=lambda x: x.name):
    """Exact, then prefix, then substring match. Ambiguity is an error."""
    want = norm(name)
    if not want:
        raise OpError(L("%s fehlt") % label)
    for test in (lambda n: n == want, lambda n: n.startswith(want), lambda n: want in n):
        hits = [i for i in items if test(norm(key(i)))]
        if len(hits) == 1:
            return hits[0]
        if hits:
            if test(want) and all(norm(key(h)) == want for h in hits):
                return hits[-1]
            raise OpError(L("%s '%s' ist mehrdeutig: %s") % (label, name, ", ".join(key(h) for h in hits[:8])))
    raise OpError(L("%s '%s' nicht gefunden. Vorhanden: %s") % (label, name, ", ".join(key(i) for i in items[:60]) or L("keine")))


def same(a, b):
    """Live hands out new wrappers for the same object, so compare with ==."""
    return a is b or a == b


def clips_of(t):
    """Arrangement clips of a track. Live raises an error for group, return and main tracks instead of an empty list."""
    try:
        return list(t.arrangement_clips)
    except (AttributeError, RuntimeError):
        return []
