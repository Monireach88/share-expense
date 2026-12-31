# Share Expense

A web app that splits the expenses of a group trip fairly, also when somebody pays the share of another person. Django 6, PostgreSQL, pages made on the server with htmx, in English, Khmer and Chinese.

This file is a map, at most 100 lines. Rules live in checks, not here.

## Commands
| You want | Type |
|---|---|
| All checks of a change | `sdlc finish` |
| The tests of one criterion | `.sdlc/test.sh acceptance -k AC_7K2M` |
| One old test file | `.sdlc/test.sh unit -k test_history` |
| Lint, migration files and all old tests (2 to 3 minutes) | `.sdlc/test.sh unit` |
| The product with an empty database | `.sdlc/test.sh serve 8765`; it prints the settings for `manage.py`. Afterwards `.sdlc/test.sh stop 8765` |
| Pictures of a page at phone and desktop width | `sdlc picture http://127.0.0.1:8765/accounts/login/` |
| New translation texts | `make messages`, then fill `locale/*/LC_MESSAGES/django.po` |

`.sdlc/test.sh` starts its own database and removes it. Never use the dev, staging or production containers for a check.

## Where things are
| You need | Read |
|---|---|
| Behaviour that changed since the workflow started | `docs/prd.md` |
| Behaviour from before | the code, `tests/test_*.py`, and the specs in `docs/` |
| How the settlement calculates | `docs/plan.md`, `apps/settlement/engine.py`; the numbers in `tests/fixtures/sheets/` are the contract |
| Who may do what | `apps/trips/access.py`, the `can_...` methods in `apps/trips/models.py` |
| Look and wording | `docs/ui_redesign.md`, `static/css/app.css` |
| Khmer and Chinese terms | `docs/translation_glossary.md` |
| Deployment | `DOCKER_SETUP.md` |
| The current work | `work/<name of the branch>/` |
| One criterion with its tests | `sdlc show AC-7K2M` |

## What a new part must follow
- Money is `Decimal`, never `float`. The engine uses exact fractions and rounds once, at the end.
- Every view of a trip starts with `get_membership()`: 404 for a stranger, 403 for a member without the right. Choices in a form are limited to the trip.
- Every text on a page is translatable, and has its Khmer and Chinese sentence.
- This repository is public: no real names, no addresses, no secrets. People in tests are "Person A" and "Person B".

## Tests
- Acceptance tests are in `tests/acceptance/`, one file for each change. They use Django's test client and the fixtures of `tests/conftest.py`. CI runs them too.
- New unit tests go into `tests/unit/`. The files `tests/test_*.py` are locked.

## When the documents are silent
Use this order: an existing pattern in this product, then the specs in `docs/`, then the library's default. Write a line `Ruling: <what>; <why>; <cost if wrong>` into the commit message and continue. Do not ask the owner.
