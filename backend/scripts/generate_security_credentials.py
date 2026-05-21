#!/usr/bin/env python3
"""
Generate encryption keys and a 32-word master passphrase for app protection.

Run from backend directory:
  python scripts/generate_security_credentials.py

Store the passphrase offline (password manager). Never commit it to git.
"""
import base64
import os
import secrets
import sys
from pathlib import Path

import hashlib
import bcrypt


def hash_master_passphrase(passphrase: str) -> str:
    normalized = " ".join(passphrase.strip().lower().split())
    digest = hashlib.sha256(normalized.encode("utf-8")).digest()
    return bcrypt.hashpw(digest, bcrypt.gensalt()).decode("utf-8")

# 256-word list (32 words => 256 bits of entropy)
WORDLIST = """
abandon ability able about above absent absorb abstract absurd abuse access
accident account accuse achieve acid acoustic acquire across act action actor
actual adapt add addict address adjust admit adult advance advice aerobic
affair afford afraid again age agent agree ahead aim air airport
aisle alarm album alcohol alert alien all alley allow almost alone
alpha already also alter always amateur amazing among amount amused analyst
anchor ancient anger angle angry animal ankle announce annual another answer
antenna antique anxiety any apart apology appear apple approve april arch
arctic area arena argue arm armed armor army around arrange arrest
arrive arrow art artefact artist artwork ask aspect assault asset assist
assume asthma athlete atom attack attend attitude attract auction audit august
aunt author auto autumn average avocado avoid awake aware away awesome
awful awkward axis baby bachelor bacon badge bag balance balcony ball
bamboo banana banner bar barely bargain barrel base basic basket battle
beach bean beauty because become beef before begin behave behind believe
below belt bench benefit best betray better between beyond bicycle bid
bike bind biology bird birth bitter black blade blame blanket blast
bleak bless blind blood blossom blouse blue blur blush board boat
body boil bomb bone bonus book boost border boring borrow boss
bottom bounce box boy bracket brain brand brass brave bread breeze
bridge brief bright bring brisk broccoli broken bronze broom brother brown
brush bubble buddy budget buffalo build bulb bulk bullet bundle bunker
burden burger burst bus business busy butter buyer buzz cabbage cabin
cable cactus cage cake call calm camera camp can canal cancel
candy cannon canoe canvas canyon capable capital captain car carbon card
cargo carpet carry cart case cash casino castle casual cat catalog
catch category cattle caught cause caution cave ceiling celery cement census
cent cereal certain chair chalk champion change chaos chapter charge chase
chat cheap check cheese chef cherry chest chicken chief child chimney
choice choose chronic chuckle chunk churn cigar cinnamon circle citizen city
civil claim clap clarify claw clay clean clerk clever click client
cliff climb clinic clip clock clog close cloth cloud clown club
clump cluster clutch coach coast coconut code coffee coil coin collect
color column combine come comfort comic common company concert conduct confirm
""".split()


def generate_passphrase(word_count: int = 32) -> str:
    return " ".join(secrets.choice(WORDLIST) for _ in range(word_count))


def main() -> None:
    field_key = base64.urlsafe_b64encode(os.urandom(32)).decode()
    lookup_pepper = base64.urlsafe_b64encode(os.urandom(32)).decode()
    jwt_secret = secrets.token_hex(32)
    passphrase = generate_passphrase(32)
    password_hash = hash_master_passphrase(passphrase)

    print("=" * 72)
    print("My Utilities — Security credentials (save offline, run once)")
    print("=" * 72)
    print()
    print("32-WORD MASTER PASSPHRASE (give to operators; never commit to git):")
    print(passphrase)
    print()
    print("Add these to backend/.env:")
    print(f"FIELD_ENCRYPTION_KEY={field_key}")
    print(f"LOOKUP_PEPPER={lookup_pepper}")
    print(f"JWT_SECRET={jwt_secret}")
    print(f"APP_MASTER_PASSWORD_HASH={password_hash}")
    print("APP_GUARD_ENABLED=true")
    print()
    print("Word count:", len(passphrase.split()))
    print("Character count:", len(passphrase))
    print("=" * 72)


if __name__ == "__main__":
    main()
