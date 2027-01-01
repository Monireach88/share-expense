"""Settings for the tests that `sdlc finish` runs: the real ones, with a quick password hash.

The real hash is slow on purpose, and nearly every test creates a user. CI still runs all tests with the real one.
"""

from config.settings import *  # noqa: F403

PASSWORD_HASHERS = ["django.contrib.auth.hashers.MD5PasswordHasher"]
