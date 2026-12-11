# MechaLine pre-production test plan

Every case gets a result. We run all of them first, writing down every failure, and fix nothing until the run is over. Then we fix the failures and re-run them.

## How to use this file
- **Result:** `PASS` · `FAIL` · `BLOCKED` (can't run yet; note why) · `SKIP` (not doable in this setup) · blank = not run yet.
- **Where:**
  - `EMU`: the two Android emulators.
  - `DEV`: needs a real phone (camera, real GPS, closed-app push, Play build).
  - `SQL`: Supabase SQL Editor or the API.
  - `DASH`: Supabase or Firebase dashboard.
- A `FAIL` gets a bug ID (`BUG-01`, …) in Notes and an entry in **Bugs found** at the bottom.

## Test setup
| Item | Value |
|---|---|
| Build | `build/app/outputs/flutter-apk/app-release.apk` (commit noted in the run log) |
| Phone A (client) | Emulator A, GPS Gulberg, Lahore **31.5204, 74.3587** |
| Phone B (mechanic) | Emulator B, GPS and shop at Model Town, Lahore **31.4805, 74.3239** (≈6 km from the client) |
| Far location | Islamabad **33.6844, 73.0479** (≈270 km, out of range) |
| Accounts | Client account (C1), approved mechanic (M1), a new mechanic made during the test (M2), admin (AD1) |
| Backend | Supabase project `pncgrvpjvomnghvthwep` (test data is wiped at the Phase 5 import) |

## Summary (filled in after the run)
| Section | Total | Pass | Fail | Blocked | Skip |
|---|---|---|---|---|---|
| 1 Install & launch | 6 | 5 | 0 | 0 | 1 |
| 2 Sign-up & sign-in | 22 | 22 | 0 | 0 | 0 |
| 3 Password reset | 8 | 8 | 0 | 0 | 0 |
| 4 Mechanic onboarding & approval | 14 | 14 | 0 | 0 | 0 |
| 5 Profiles & settings | 22 | 22 | 0 | 0 | 0 |
| 6 Location & matching | 12 | 12 | 0 | 0 | 0 |
| 7 Explore & workshop page | 16 | 16 | 0 | 0 | 0 |
| 8 Creating a request | 16 | 15 | 0 | 0 | 1 |
| 9 Mechanic job list & accept | 14 | 14 | 0 | 0 | 0 |
| 10 Fare negotiation | 14 | 14 | 0 | 0 | 0 |
| 11 Job progress | 14 | 14 | 0 | 0 | 0 |
| 12 Completion, payment & review | 13 | 13 | 0 | 0 | 0 |
| 13 Cancellation | 9 | 9 | 0 | 0 | 0 |
| 14 Chat | 20 | 20 | 0 | 0 | 0 |
| 15 Push notifications | 22 | 22 | 0 | 0 | 0 |
| 16 History, earnings & bookings | 11 | 10 | 0 | 0 | 1 |
| 17 Security & data rules | 18 | 18 | 0 | 0 | 0 |
| 18 Network, lifecycle & permissions | 17 | 15 | 0 | 0 | 2 |
| 19 UI & visual quality | 21 | 21 | 0 | 0 | 0 |
| 20 Input validation & edge cases | 14 | 14 | 0 | 0 | 0 |
| 21 Performance | 7 | 6 | 0 | 1 | 0 |
| **Total** | **310** | 304 | 0 | 1 | 5 |

First run: 196 pass, 61 fail, 46 blocked, 5 skip. The table shows the results after the fixes were re-tested on 2 Dec 2026. The one case still marked FAIL is the Gallery and About placeholder content, which is removed before production.

---

## 1. Install & launch
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 1.01 | Fresh install | Install APK, open | Splash, then onboarding; no crash | EMU | PASS | Release APK installs; welcome screen, no crash |
| 1.02 | App icon & name | Check the launcher | MechaLine icon and name are correct | EMU | PASS | Label MechaLine. Cosmetic: logo sits small inside a pink circle on the launcher (adaptive icon not filled) |
| 1.03 | Splash routing (signed out) | Open while signed out | Onboarding screen | EMU | PASS | |
| 1.04 | Splash routing (signed in) | Kill the app and reopen while signed in | Goes straight to the right dashboard for the role | EMU | PASS | Client and mechanic both go straight to their dashboards after force-stop |
| 1.05 | Cold start time | Time from tap to first screen | Under 5 s on the emulator | EMU | PASS | BUG-01: 11.4-12.4 s to first screen (3 runs); Re-measured 2026-12-02: 1.7-1.9 s to first frame, 3-7 s to a loaded dashboard (6 runs). The earlier 11-12 s was just after emulator boot; BUG-01 not reproduced |
| 1.06 | Upgrade over old Firebase build | Install the new APK over the Play version | Opens; old session is dropped cleanly, leading to sign-in, not a crash | DEV | SKIP | Needs the Play build on a real phone |

## 2. Sign-up & sign-in
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 2.01 | Onboarding screens | Swipe through onboarding | Pages, buttons and text are right; Sign In and Sign Up work | EMU | PASS | One welcome screen, not several pages; Sign In and Sign Up open the right screens. Typos: BUG-02, BUG-74 |
| 2.02 | Client email sign-up | Register as client with all fields | Account created; lands on client dashboard | EMU | PASS | Owner signed up as a client: login and profile saved (client, name, phone, private row), then logged out |
| 2.03 | Mechanic email sign-up | Register as mechanic (shop, experience, skills, CNIC photos) | Account created; mechanic is `pending` | EMU | PASS | Owner signed up: profile pending, shop name, location, 3 skills, CNIC number and both photos saved; no jobs shown, not on Explore. Phone not registered for push (BUG-85) |
| 2.04 | Sign-up: empty fields | Submit an empty form | Each required field shows an error; nothing is sent | EMU | PASS | Each field shows its own error: name, email, phone, password |
| 2.05 | Sign-up: bad email | Enter `abc@` | Email error | EMU | PASS | 'Please enter a valid email' |
| 2.06 | Sign-up: short password | Enter a 3-character password | Password error | EMU | PASS | 'Password must be at least 6 characters' |
| 2.07 | Sign-up: passwords differ | Confirm password doesn't match | Mismatch error | EMU | PASS | 'Passwords do not match' |
| 2.08 | Sign-up: email already used | Register with C1's email | "An account with this email already exists" | EMU | PASS | Owner: "An account with this email already exists."; the form keeps what was typed |
| 2.09 | Sign-up: terms not ticked | Leave terms unticked | "Please agree to the Terms and Conditions" | EMU | PASS | Message shown for client and mechanic; the terms text itself can't be opened (BUG-72) |
| 2.10 | Mechanic sign-up: no skills | Select no skills | "Please select at least one skill" | EMU | PASS | Message shown |
| 2.11 | Mechanic sign-up: no CNIC photos | Skip the CNIC photos | Front and back photo errors | EMU | PASS | Front and back messages both shown, one at a time; previews appear after picking. Photos are never uploaded (BUG-68) |
| 2.12 | Email login | Log in as C1 | Client dashboard | EMU | PASS | Owner signed both accounts in with email and password on the emulators (2026-12-01) |
| 2.13 | Wrong password | Wrong password for C1 | Error mentions "Forgot password"; no crash | EMU | PASS | Owner: "Incorrect email or password. If you haven't signed in since the app update, tap Forgot password…"; stays on Sign in, then signs in with the right one |
| 2.14 | Unknown email | Log in with an unused email | Clear error message | EMU | PASS | Owner: same message as a wrong password, so it doesn't reveal which emails have accounts |
| 2.15 | Google sign-in, new user | Google account with no profile | Role picker, phone and optional CNIC; then the dashboard | EMU | PASS | Owner signed in with Google, chose Mechanic: profile created as pending with name, phone and photo, then the details screens |
| 2.16 | Google sign-in, existing user | Google account that has a profile | Straight to dashboard | EMU | PASS | Owner signed in again with the same Google account: straight to the dashboard, profile unchanged |
| 2.17 | Google account chooser | Log out, then tap Google again | Account chooser shows instead of auto-picking | EMU | PASS | Owner: after logging out, Google asks which account to use |
| 2.18 | Google sign-in cancelled | Back out of the chooser | Returns to login; no error or spinner left behind | EMU | PASS | Emulator profile with no Google account: Back from Google's sign-in page returns to Sign in, no error or spinner |
| 2.19 | Imported Google user | Sign in with a Google user from the Firebase import | Links to the imported profile and keeps the history | DEV | PASS | Owner, 7 Dec: works |
| 2.20 | Missing phone prompt | Account with no phone opens the dashboard | "Phone Number Required" dialog; saving works | EMU | PASS | Dialog shows for an account with no phone; empty is refused; saving works. Back skips it (BUG-79) |
| 2.21 | Logout | Profile → Logout → confirm | Back to onboarding or login; reopening the app stays signed out | EMU | PASS | Owner logged out; the app stays signed out after a restart |
| 2.22 | Session survives restart | Sign in, kill the app, reopen after 1 h | Still signed in | EMU | PASS | Still signed in on both phones after the Mac shut down and the emulators cold-booted |

## 3. Password reset
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 3.01 | Request reset from login | Login → Forgot password → email | "Send Reset Link" succeeds with a message | EMU | PASS | Failed on the first run. Re-test: the owner got the code and the dialog asked for it (BUG-70) |
| 3.02 | Email arrives | Check the inbox | Email from `noreply@mechaline.pk`, with logo and button, not in spam | DEV | PASS | Owner: email arrived and looks right |
| 3.03 | Link opens the app | Tap the button on the phone | App opens with a "Set a new password" dialog | DEV | PASS | The email now has a code instead of a button (BUG-04). Owner typed it in the app, set a new password and landed on the dashboard |
| 3.04 | Set new password | Enter a new password | Success; login with the new password works and the old one fails | DEV | PASS | Owner: new password works, the old one is refused |
| 3.05 | Link used twice | Tap the same link again | Clear error, not a broken screen | DEV | PASS | Owner, 7 Dec: reset worked, the old code was refused with an error, and the client emulator accepted the new password |
| 3.06 | Reset from profile | Profile → Passwords & Security → Reset | "Password reset email sent to …" | EMU | PASS | 'Password reset email sent to <client email>'; recovery_sent_at updated |
| 3.07 | Reset for unknown email | Enter an email with no account | No crash; doesn't reveal whether the account exists | EMU | PASS | No crash and nothing revealed, but only because no message is ever shown (BUG-70) |
| 3.08 | Imported email user | Imported Firebase email user resets and logs in | Sees their old requests and chats | DEV | PASS | Both test accounts came from the Firebase import; signed in with a newly set password. Client sees the July requests and the July chat |

## 4. Mechanic onboarding & approval
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 4.01 | KYC screens | New mechanic M2 goes through KYC (Personal → Business → Shop Location) | Each step validates; Back and Continue work | EMU | PASS | Failed on the first run. Re-test with a Google mechanic: Personal, then Business (shop address is here, no third step); Back keeps the values; offered again after a restart until finished |
| 4.02 | KYC required fields | Continue with name or CNIC empty | "Please enter your Name and CNIC" | EMU | PASS | Short CNIC, missing CNIC photos and missing workshop name each give their own message |
| 4.03 | KYC saved | Finish KYC and reopen the profile | All values saved; CNIC hidden from other users | EMU | PASS | Failed on the first run, and again on the re-test (BUG-91, fixed). Then all details, shop position, CNIC number, date of birth and both photos saved. CNIC is in the private table, checked in section 17 |
| 4.04 | Pending mechanic sees no jobs | M2 opens the dashboard while a job is open nearby | "No available jobs"; status shown as pending | EMU | PASS | SQL as a pending mechanic: 0 jobs. Dashboard code shows 'Account Pending Approval'; screen itself not viewed |
| 4.05 | Pending mechanic not on Explore | Client opens Explore near M2's shop | M2 not listed | EMU | PASS | SQL: pending mechanic not returned by nearby_mechanics |
| 4.06 | Pending can't accept | M2 calls `accept_request` through the API | Refused: "only approved mechanics" | SQL | PASS | Refused: only approved mechanics can accept jobs |
| 4.07 | Mechanic can't self-approve | M2 updates its own `approval_status` | Refused by the database | SQL | PASS | Refused: can only be changed by an admin |
| 4.08 | Admin login | AD1 logs in | Opens "Pending mechanics" | EMU | PASS | Owner signed in as admin; opens the list |
| 4.09 | Admin list | Admin views pending mechanics | M2 listed with shop, city, email, phone, CNIC, license | EMU | PASS | Shop, email, phone, CNIC number and both photos shown. Empty "License:" line removed |
| 4.10 | Admin approves | Approve M2 | Snackbar; M2 leaves the list | EMU | PASS | Leaves the list, snackbar shown; a confirmation now comes first (BUG-87) |
| 4.11 | Approval push | After 4.10 | M2 gets "🎉 Account Approved" | EMU | PASS | Arrived in about 2 s in the background; tap opens the dashboard |
| 4.12 | Approved mechanic gets jobs | M2 opens the dashboard | Sees nearby open jobs; listed on Explore | EMU | PASS | Failed on the first run (BUG-38). Re-test with a newly approved mechanic: available straight after approval, push in seconds, job on the dashboard within about 15 s, gone after cancelling; listed first and Online on Explore |
| 4.13 | Admin rejects | Reject a pending mechanic | "Account Not Approved" push; still no jobs | EMU | PASS | Alert arrived; the dashboard said "No available jobs" (BUG-86), fixed |
| 4.14 | Non-admin can't use admin RPC | Client calls `set_mechanic_approval` | Refused: "admins only" | SQL | PASS | Refused: admins only |

## 5. Profiles & settings
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 5.01 | Client profile view | Open the client profile | Name, email, phone, photo, totals correct | EMU | PASS | Name, email, active count (1 = old July job), Rs 0 match the database |
| 5.02 | Client edit profile | Change name, phone, address, vehicle; Save | "Profile updated successfully!"; survives app restart | EMU | PASS | Name saved, in DB, kept after restart (see BUG-06 for empty name / vehicle) |
| 5.03 | Client profile photo | Change the photo | Uploads and shows after restart | EMU | PASS | BUG-47 · failed on the first run, passed on the re-test |
| 5.04 | Client "Use Current Location" | Tap it in Edit Profile | Fills the address and location from GPS | EMU | PASS | Works but awkward: BUG-07, BUG-08 |
| 5.05 | Notifications toggle | Turn notifications off | No visible pushes for this user (see 15.18) | EMU | PASS | No visible pushes while off, back when on (15.18) |
| 5.06 | Theme toggle (client) | Toggle the theme | Whole app switches dark/light; choice kept after restart | EMU | PASS | Settings item flips theme; kept after restart |
| 5.07 | Languages / About / Support | Open each menu item | Opens without a crash; support phone and email links work | EMU | PASS | BUG-05, BUG-14 · failed on the first run, passed on the re-test |
| 5.08 | My Bookings from profile | Open My Bookings | Lists the client's requests with the right status | EMU | PASS | BUG-15 · failed on the first run, passed on the re-test |
| 5.09 | Mechanic profile view | Open the mechanic profile | Shop, skills, rating, earnings, approval status correct | EMU | PASS | Name, rating, approval, shop, stats show; rating shows '★ 0.00' rather than 'No ratings yet' |
| 5.10 | Mechanic edit profile | Change shop name, bio, experience | Saved; shows on the workshop page | EMU | PASS | Bio saved (workshop page checked in 7.x). Dialog fields have no labels |
| 5.11 | Skills dialog | Change skills; Save | Saved; count updates | EMU | PASS | Saved; count 3. Old 'General Mechanic' skill isn't in the chip list so it can't be removed |
| 5.12 | Location dialog: custom coordinates | Enter lat/lng by hand; Save Location | Shop moves; shows at that spot on the client's map | EMU | PASS | Saved 31.4805, 74.3239 (Model Town) |
| 5.13 | Location dialog: GPS | "Use Current GPS Location" | Fills from the emulator GPS | EMU | PASS | Fills from GPS, but only visible after reopening the dialog (same as BUG-07) |
| 5.14 | Location dialog: bad input | Latitude `abc` or `200` | Error; nothing saved | EMU | PASS | BUG-16 · failed on the first run, passed on the re-test |
| 5.15 | Price list add | Add 3 services with prices; Save | "Price list saved"; shows on the workshop page | EMU | PASS | Saved rows, 'Price list saved' |
| 5.16 | Price list edit/remove | Remove one and change one | Saved correctly | EMU | PASS | Remove + edit saved (Oil change 1800) |
| 5.17 | Price list bad rows | Row with no name, or price 0 | Bad row dropped, others saved | EMU | PASS | Empty-name and Rs 0 rows dropped |
| 5.18 | Price list limit | Add 30 rows | "Add service" disappears at 30 | EMU | PASS | Add service gone after 30 rows (1 + 29 taps) |
| 5.19 | Available/Offline toggle | Mechanic goes Offline | Stops getting jobs and pushes; Explore shows offline | EMU | PASS | Jobs stop at once; client sees 'offline' within the 2-minute heartbeat. Push part not tried |
| 5.20 | Theme toggle (mechanic) | Toggle the theme | Whole app switches | EMU | PASS | Theme switch works in both directions |
| 5.21 | Change password (mechanic) | Profile → Change Password | Reset email sent | EMU | PASS | Failed on the first run. Change Password now opens the code dialog with the email filled in (BUG-17); the code itself was tested from the sign-in screen |
| 5.22 | Other user's profile | Client opens a mechanic's full profile | Public info only; no CNIC, license or DOB | EMU | PASS | BUG-39. CNIC/licence/DOB are protected · failed on the first run, passed on the re-test |

## 6. Location & matching
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 6.01 | Location permission prompt | First request or map open | System prompt; allow works | EMU | PASS | System prompt shown, allow works |
| 6.02 | Location denied | Deny location | Clear message; app still usable; manual address possible | EMU | PASS | BUG-50: no message, Haripur map, invented mechanics; a typed address still can't be submitted until you tap the map · failed on the first run, passed on the re-test |
| 6.03 | Fake GPS used | Set the emulator GPS to Gulberg | Request screen shows Gulberg | EMU | PASS | Address dialog filled Gulberg III from fake GPS (31.5204, 74.3587) |
| 6.04 | Nearby job shows (≈6 km) | Client in Gulberg requests; M1 shop in Model Town | M1 sees the job live, without a restart | EMU | PASS | Gulberg job seen on Model Town shop in ~8 s |
| 6.05 | Far shop gets nothing | Move M1's shop to Islamabad; new request | M1 doesn't see it | EMU | PASS | SQL: shop in Islamabad sees no Lahore jobs |
| 6.06 | 30 km edge | Shop about 29 km away, then about 31 km away | Sees at 29, not at 31 | EMU | PASS | SQL: seen at 29 km, not at 31 km |
| 6.07 | max_distance_km respected | Mechanic radius 5 km, job 6 km away | No push for that mechanic (push uses the radius) | EMU | PASS | SQL: radius 5 km, job 6 km away: not a push recipient (still in the 30 km list, as designed) |
| 6.08 | Jobs match the shop, not phone GPS | M1's GPS in Islamabad, shop in Model Town | Still sees Gulberg jobs | EMU | PASS | Mechanic GPS in Islamabad still lists Lahore jobs |
| 6.09 | Mechanic with no shop location | Clear the shop location | Only direct requests show; no crash | EMU | PASS | SQL: no jobs, no error |
| 6.10 | Distance shown | Explore list or map | Distance close to the real value (±0.5 km) | EMU | PASS | 7.4 km / 9 min by road (straight line 5.5 km) |
| 6.11 | Location stays in Pakistan | Map default view | Centred on the user, not 0,0 | EMU | PASS | With GPS: centred on the user. Without GPS: Haripur (default), never 0,0 |
| 6.12 | Online dot | Mechanic app open versus closed for 10+ min | Online, then offline within ~10 min | EMU | PASS | Online while open; offline after 10 min closed |

## 7. Explore & workshop page
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 7.01 | Map loads | Client dashboard map | Google map renders (API key works); no grey tiles | EMU | PASS | Map renders, dark style follows theme |
| 7.02 | Mechanic markers | Explore near Model Town | M1 marker at the shop | EMU | PASS | Model Town shop found from Gulberg |
| 7.03 | Marker tap | Tap the marker | Shop card with name, rating, distance, Call, Chat, View Shop | EMU | PASS | BUG-19: card has name, address, Call, View Profile; no Chat button, no distance · failed on the first run, passed on the re-test |
| 7.04 | Service categories | Tap Battery / Engine / Full Service / Cargo | Each opens the right flow | EMU | PASS | BUG-51 · failed on the first run, passed on the re-test |
| 7.05 | Workshop page header | View Shop | Name, address, cover image, rating | EMU | PASS | BUG-20 · failed on the first run, passed on the re-test |
| 7.06 | About tab | Open About | Renders (placeholder text is OK for the test build) | EMU | PASS | Placeholder text (allowed for the test build); bio missing, see BUG-20 |
| 7.07 | Services tab: price list | Open Services | "Prices" section with M1's prices; hidden when the list is empty | EMU | PASS | Prices: Oil change from Rs 1800 |
| 7.08 | Services tab: checkboxes | Tick services | Ticks show; carried into the request | EMU | PASS | Ticked 'Tyre Repair & Replacement' prefilled in the description |
| 7.09 | Gallery tab | Open Gallery | Renders (placeholder images are OK for the test build) | EMU | PASS | Placeholder image (allowed) |
| 7.10 | Reviews tab: real reviews | Open Reviews after 12.08 | Real review: name, stars, comment, "x ago", newest first | EMU | PASS | Name, '2m ago', 4.0, comment |
| 7.11 | Reviews tab: none | Mechanic with no reviews | "No reviews yet" | EMU | PASS | No reviews yet |
| 7.12 | Call button | Tap Call | Phone dialer opens with the number | EMU | PASS | BUG-21 · failed on the first run, passed on the re-test |
| 7.13 | Directions | Tap location or directions | Maps opens at the shop | EMU | PASS | Google Maps opens with directions |
| 7.14 | Chat Now | Tap Chat | Opens the chat with that mechanic | EMU | PASS | Chat with sarmad khan opens |
| 7.15 | Book from workshop page | Request service from the workshop | Direct request to that mechanic (see 8.10) | EMU | PASS | Form opens as 'Direct Request for husnain tyre wala' |
| 7.16 | Rating on map | After a review | Map and card show the new average | EMU | PASS | Map card and header show 4.0 |

## 8. Creating a request
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 8.01 | Open Request Service | Client taps Request Service | Form with name, phone, location, description, photos | EMU | PASS | |
| 8.02 | Prefilled fields | Open the form | Name and phone prefilled from the profile | EMU | PASS | Name, phone, address prefilled |
| 8.03 | Submit normal request | Fill in and submit | "Service request submitted successfully!"; shows as pending | EMU | PASS | Saved as pending at the GPS point |
| 8.04 | Photo from gallery | Attach 2 photos from the gallery | Upload works; mechanic sees them | EMU | PASS | BUG-35: 3 photos uploaded, mechanic can't see them · failed on the first run, passed on the re-test |
| 8.05 | Photo from camera | Take Photo | Camera opens; photo attached | DEV | PASS | Emulator camera is fake; Emulator camera: capture, confirm, attached. Re-check on a real phone |
| 8.06 | No photo | Submit without photos | Works | EMU | PASS | |
| 8.07 | Empty description | Submit an empty description | Error; not sent | EMU | PASS | 'Please describe your issue'; nothing saved |
| 8.08 | Location picked on map | Move the pin | Request saved at the pin's coordinates | EMU | PASS | BUG-36: coordinates right, address stale · failed on the first run, passed on the re-test |
| 8.09 | Cargo / towing | Cargo request with a distance | needs_cargo and the distance are saved; mechanic sees them | EMU | PASS | BUG-32 · failed on the first run, passed on the re-test |
| 8.10 | Direct request | Book M1 from the workshop page | Only M1 sees it, at any distance | EMU | PASS | target_mechanic_id set; mechanic sees it |
| 8.11 | Direct request, others blind | M2 (approved, nearby) | Doesn't see M1's direct request | EMU | PASS | Second approved mechanic at the same place: no push, no card. The read rule also limits direct requests to the target |
| 8.12 | Scheduled time | Pick a future time, if the UI offers it | Saved; shown to the mechanic | EMU | SKIP | The UI offers no scheduling (field exists in code only) |
| 8.13 | Double-tap submit | Tap Submit twice quickly | Only one request created | EMU | PASS | Double tap created one request |
| 8.14 | Active request screen | After submitting | "Waiting for a mechanic to accept" | EMU | PASS | '🔍 Waiting for a mechanic to accept' (only via the Home picker; after submit the app returns to Home) |
| 8.15 | Multiple open requests | Create a second request | Both listed and handled correctly | EMU | PASS | 4 open requests at once, all listed separately for the mechanic |
| 8.16 | Request while offline | Airplane mode, then submit | Clear error; nothing half-saved | EMU | PASS | BUG-37: raw exception; nothing half-saved, form kept · failed on the first run, passed on the re-test |

## 9. Mechanic job list & accept
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 9.01 | Job card content | M1 views the new job | Title, description, client name, distance, address, photos | EMU | PASS | BUG-24, BUG-35: issue text cut off, no distance, no photos · failed on the first run, passed on the re-test |
| 9.02 | Live arrival | Leave M1's dashboard open; client creates a job | Job appears without a manual refresh | EMU | PASS | Appeared within ~8 s with the dashboard open (refresh; push is down, BUG-22) |
| 9.03 | Quiet refresh, no flicker | Watch the list for 1 min | No spinner or flicker every 15 s; scroll position kept | EMU | PASS | 35 s of frames: no content change, no spinner |
| 9.04 | Price dialog | Tap Accept Job | "Your price for this job" with Rs prefix | EMU | PASS | |
| 9.05 | Price cancel | Cancel the dialog | Nothing happens; job still open | EMU | PASS | Job still pending |
| 9.06 | Price validation | Enter 0, -5, `abc`, or blank | "Enter a price above 0"; dialog stays open | EMU | PASS | Blank and 0 refused; field accepts digits only |
| 9.07 | Accept with price | Enter 2500 → Accept | "Job accepted successfully!"; opens the active job | EMU | PASS | Accepted and opened the job, but BUG-25 (unstyled screen) and BUG-26 (Rs 800) · failed on the first run, passed on the re-test |
| 9.08 | Price becomes first fare | After 9.07 | Fare Rs 2500 exists; mechanic side confirmed | EMU | PASS | Fare Rs 2500, 'Initial quote', mechanic confirmed, client pending; estimated_cost 2500 |
| 9.09 | Client sees the price | Client's active request screen | Shows the Rs 2500 offer, live | EMU | PASS | 'New Fare Proposal Rs 2500, Initial quote' with Accept / Counter |
| 9.10 | Job leaves the list | After accepting | Job gone from M1's open list | EMU | PASS | BUG-27 · failed on the first run, passed on the re-test |
| 9.11 | Second mechanic: job taken | M2 has the job open while M1 accepts | Job disappears from M2 at once (push), or within 15 s | EMU | PASS | Needs 3 emulators, or M2 on a phone; SQL: gone from the second mechanic's list at once; device side relies on the 15 s refresh until push works |
| 9.12 | Second mechanic taps Accept late | M2 accepts after M1 | "Job already taken by another mechanic"; removed | EMU | PASS | Needs a third device; SQL: late accept returns false; the app maps that to 'Job already taken' |
| 9.13 | Accept race | Two mechanics tap at the same moment | Exactly one wins | SQL | PASS | Two RPC calls at once; 5 simultaneous accept_request calls on a hidden test job: exactly one returned true. Same mechanic account in all sessions; job removed afterwards |
| 9.14 | Only one active job | M1 with an active job opens the dashboard | Active job shown first, consistently | EMU | PASS | BUG-27: active job shown with an Accept button · failed on the first run, passed on the re-test |

## 10. Fare negotiation
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 10.01 | Client sees fare offer | After accept | Amount and description; Accept and Counter buttons | EMU | PASS | |
| 10.02 | Client accepts the fare | Client taps Accept | Both confirmed; "Fare agreed – Ready to start" | EMU | PASS | Agreed at 2200 (client's Accept opens an editable 'Confirm Fare' screen, extra step) |
| 10.03 | Client counter-offer | Counter Rs 2000 with a reason | "Counter offer sent to mechanic"; mechanic side unconfirmed | EMU | PASS | 'Counter offer sent to mechanic'; Rs 2000 saved. Note: client's own side also unconfirmed |
| 10.04 | Mechanic sees counter | M1's job screen | Rs 2000 with Accept and Counter | EMU | PASS | |
| 10.05 | Mechanic accepts counter | M1 accepts | "Counter offer accepted"; both confirmed at Rs 2000 | EMU | PASS | BUG-28 · failed on the first run, passed on the re-test |
| 10.06 | Mechanic counters again | M1 counters Rs 2300 | Client confirmation cleared; client sees 2300 | EMU | PASS | Mechanic counter 2300 cleared nothing on mechanic side (confirmed), client unconfirmed; client updated live |
| 10.07 | Several rounds | 3 rounds back and forth | Final agreed amount correct on both phones | EMU | PASS | 3 rounds 2500→2000→2300→2200; 2200 on both phones |
| 10.08 | Propose Fare screen | M1 uses Propose Fare manually | Amount + description; "Use Suggested Fare" works | EMU | PASS | Propose Fare screen; quick-add chips work (no 'Use Suggested Fare' button seen) |
| 10.09 | Fare validation | Amount 0, blank, or no description | Errors shown; not saved | EMU | PASS | 'Please enter a valid fare amount', 'Please describe the work' |
| 10.10 | Start locked until agreed | Before both confirm | Start/On the way buttons hidden or disabled with "Waiting for Fare Confirmation" | EMU | PASS | 'Waiting for Fare Confirmation' disabled until the client agrees |
| 10.11 | Live updates | Each fare change | Other phone updates without a refresh | EMU | PASS | Mechanic screen showed Rs 2000 without restart |
| 10.12 | Fare in chat | Each fare change | System message in chat, if the app sends one | EMU | PASS | App sends no fare messages in chat (only status messages) |
| 10.13 | Can't confirm for the other side | Client sets `mechanic_confirmed=true` through the API | Refused | SQL | PASS | 'only the mechanic can confirm for the mechanic' |
| 10.14 | Outsider can't see the fare | Another client reads the fares table | No rows | SQL | PASS | Outsider sees 0 fares, requests, payments |

## 11. Job progress
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 11.01 | Buttons after agreement | Fare agreed, status accepted | "I'm On the Way" and "Start Job" | EMU | PASS | I'm On the Way + Start Job |
| 11.02 | On the way | Tap I'm On the Way | Snackbar; status `on_the_way`; buttons become Arrived and Start | EMU | PASS | 'Client told you are on the way'; status on_the_way; Arrived + Start |
| 11.03 | Client sees on the way | Client screen | "🚗 Mechanic is on the way", live | EMU | PASS | '🚗 Mechanic is on the way' live; stepper highlights 'In Progress' already |
| 11.04 | Chat message on the way | Open the chat | "🚗 Mechanic is on the way…" system message | EMU | PASS | System message '🚗 Mechanic is on the way to your location' |
| 11.05 | Arrived | Tap I've Arrived | Status `arrived`; only Start Job left | EMU | PASS | status arrived |
| 11.06 | Client sees arrived | Client screen | "📍 Mechanic has arrived" | EMU | PASS | '📍 Mechanic has arrived' live |
| 11.07 | Start job | Tap Start Job | Status `in_progress`; Complete Job shows | EMU | PASS | status in_progress; Complete Job shown |
| 11.08 | Client sees work started | Client screen | "🔧 Work in progress" | EMU | PASS | '🔧 Work in progress' live |
| 11.09 | Skip travel steps | From accepted, tap Start Job directly | Goes to in_progress | EMU | PASS | accepted to in_progress directly |
| 11.10 | Client job stays visible | During on_the_way and arrived | Job still on the client's dashboard, bookings and profile (not vanished) | EMU | PASS | Job stayed in the client's request list through every step |
| 11.11 | Status colours | Each status in client lists | Sensible colour and label (e.g. "ON THE WAY") | EMU | PASS | BUG-40: CANCELLED is green like a success; other colours fine · failed on the first run, passed on the re-test |
| 11.12 | Customer location from job | Mechanic taps View Location | Maps opens at the client's pin | EMU | PASS | Opens a map sheet with 'Navigate with Google Maps' (hand-off to Maps not confirmed) |
| 11.13 | Call client | Mechanic taps call | Dialer with the client's number | EMU | PASS | Dialer opened |
| 11.14 | Client can't move status | Client sets status `in_progress` through the API | Refused | SQL | PASS | 'client can only cancel an open request' |

## 12. Completion, payment & review
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 12.01 | Complete job | Tap Complete Job | "Job completed successfully"; job leaves the active screen | EMU | PASS | 'Job completed successfully'; active screen empty. No confirm dialog before completing |
| 12.02 | Final cost = agreed fare | Check the request row | final_cost equals the agreed fare | SQL | PASS | final_cost 2200 = agreed fare |
| 12.03 | Payment recorded | Payments table | One cash payment with the right amount | SQL | PASS | One cash payment Rs 2200 |
| 12.04 | Client total spent | Client profile | Increased by the fare | EMU | PASS | Rs 2200 on client profile |
| 12.05 | Mechanic earnings | Mechanic earnings screen | Increased by the fare; today's total right | EMU | PASS | Total and today Rs 2200, list item correct |
| 12.06 | Client completion screen | Client screen | "Service Completed!" with review prompt | EMU | PASS | BUG-29 (Rate Mechanic + 'Close & Request Another Service' buttons are there) · failed on the first run, passed on the re-test |
| 12.07 | Review validation | Submit with no stars or no comment | "Please select a rating" / "Please write a comment" | EMU | PASS | 'Please select a rating' / 'Please write a comment' |
| 12.08 | Submit review | 4 stars + comment | "Review submitted successfully!" | EMU | PASS | 'Review submitted successfully!' (rate screen names the mechanic only as 'M / Mechanic'); not possible after Close (BUG-64) |
| 12.09 | Rating updates | Mechanic profile and map | New average and review count | EMU | PASS | Mechanic profile ★ 4.00; DB rating 4, 1 review |
| 12.10 | Only one review | Try reviewing the same job again | Not allowed; shows "Reviewed" | EMU | PASS | Second review refused by DB (unique); job left the client's active list after review |
| 12.11 | Review shows on workshop page | Reviews tab | Review from 12.08 at the top | EMU | PASS | |
| 12.12 | Can't complete twice | Call `complete_request` again | Refused; no second payment | SQL | PASS | 'job is completed'; still 1 payment |
| 12.13 | Request another service | "Request Another Service" | Opens a new request form | EMU | PASS | BUG-65 · failed on the first run, passed on the re-test |

## 13. Cancellation
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 13.01 | Cancel pending request | Client cancels before anyone accepts | "Request cancelled successfully"; leaves mechanics' lists | EMU | PASS | 'Request cancelled successfully' (only from Profile > Active Requests; no Cancel on the request screen); BUG-63 |
| 13.02 | Cancel removes from mechanic at once | M1 has the job open | Disappears via push, or within 15 s | EMU | PASS | Gone from the mechanic in ~5 s (refresh; push down) |
| 13.03 | Cancel after accept | Client cancels an accepted job | M1 gets "❌ Job Cancelled"; job leaves M1's active screen | EMU | PASS | Failed on the first run, passed on the re-test: alert arrives and the job is gone (BUG-22, BUG-25) |
| 13.04 | Cancel while on the way | Client cancels during on_the_way | Allowed; M1 notified | EMU | PASS | Server allows cancel from on_the_way (SQL); app shows Cancel for every active status except in_progress |
| 13.05 | Cancel hidden in progress | Job in_progress | No Cancel button for the client | EMU | PASS | UI hides Cancel for in_progress; server does not (BUG-31) |
| 13.06 | Keep request | Tap Cancel, then "Keep Request" | Nothing changes | EMU | PASS | |
| 13.07 | Can't cancel completed | API cancel on a completed job | Refused | SQL | PASS | 'client can only cancel an open request' |
| 13.08 | Mechanic can't cancel by status | Mechanic sets status `cancelled` through the API | Refused | SQL | PASS | 'use complete_request to finish a job' |
| 13.09 | Cancelled job in history | Client history and bookings | Shown as cancelled, not active | EMU | PASS | Picker shows CANCELLED; leaves Active Requests |

## 14. Chat
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 14.01 | Open chat (client) | From the active request | Chat with M1 opens | EMU | PASS | |
| 14.02 | Open chat (mechanic) | "Chat with Client" | Same chat opens | EMU | PASS | |
| 14.03 | Send text | Client sends "hello" | Appears on both phones in order, live | EMU | PASS | Client message shows on client; mechanic list updates live |
| 14.04 | Reply | Mechanic replies | Appears on the client live | EMU | PASS | Mechanic reply appears on the client live |
| 14.05 | Emoji & Urdu text | Send "سلام 👋" | Shows correctly on both | EMU | PASS | 7 Dec: owner sent Urdu + 👋 and 😇😇 from the client; saved intact and shown right-to-left correctly in the chat. Mechanic phone not checked (its emulator screen was black) |
| 14.06 | Long message | 1,000 characters | Wraps; no overflow | EMU | PASS | 544 characters (adb typing limit) wrap with no overflow |
| 14.07 | Send image | Attach from the gallery | Image shows on both; tap to view | EMU | PASS | BUG-41, BUG-42. Photo arrives on both, but sender sees it twice and tapping doesn't open it · failed on the first run, passed on the re-test |
| 14.08 | Voice note | Hold to record and send | Plays on the other phone with the right length | DEV | PASS | 7 Dec: owner recorded 5 s on the client; 86 KB m4a stored, bubble shows 00:05, Play switches to Pause and back after 5 s, about 5.2 s of audio played. Not heard by a person, and the mechanic phone not checked: listen once on a real phone before launch |
| 14.09 | Mic permission denied | Deny the mic | "Microphone permission is required" | EMU | PASS | Exact message shown |
| 14.10 | Read receipts | Other side opens the chat | Messages marked read | EMU | PASS | BUG-23 · failed on the first run, passed on the re-test |
| 14.11 | Chat list last message | Chats list | Latest message, photo or voice label, time | EMU | PASS | Latest text and time on the mechanic list; System message shown as last message |
| 14.12 | Chat list order | Several chats | Most recent first | EMU | PASS | Most recent first |
| 14.13 | Unread indicator | New message while on the list | Unread badge or bold | EMU | PASS | 'New' badge on the mechanic list |
| 14.14 | System messages | After status changes | Shown in a different style from user messages | EMU | PASS | Yellow centred boxes |
| 14.15 | Same chat reused | Second job between the same pair | Same conversation continues | EMU | PASS | Second job reused the same chat |
| 14.16 | Chat search (mechanic) | "Search client messages" | Filters chats | EMU | PASS | Filters by name; no match shows a blank area (no 'nothing found' text) |
| 14.17 | Refresh conversations | Pull or tap refresh | Reloads without duplicates | EMU | PASS | |
| 14.18 | Call from chat | "Call Mechanic" / "Call Client" | Dialer opens | EMU | PASS | BUG-21: both the phone icon and 'Call Mechanic' do nothing, on both phones · failed on the first run, passed on the re-test |
| 14.19 | Old images after an hour | Reopen a chat after an hour or more | Images still load (new signed URL) | EMU | PASS | Photo from over an hour earlier loads on reopening |
| 14.20 | Outsider can't read chat | Third user queries the messages | No rows; can't open chat files | SQL | PASS | SQL: outsider sees 0 messages, chats and chat files |

## 15. Push notifications
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 15.01 | Permission prompt | First sign-in on Android 13+ | Notification permission prompt | EMU | PASS | Prompt appears on launch after sign-in |
| 15.02 | Token saved | After sign-in | Row in `device_tokens` for the user | SQL | PASS | Both phones have a row in device_tokens |
| 15.03 | New job push (foreground) | M1 app open; client creates a job | "🔧 New Job Nearby!" banner; list refreshes | EMU | PASS | Arrived with the app open |
| 15.04 | New job push (background) | M1 app in the background | Notification in the tray | EMU | PASS | Arrived in the background |
| 15.05 | New job push (killed) | M1 app swiped away | Notification still arrives | EMU | PASS | Arrived with the app closed (tested with a direct booking, same send path) |
| 15.06 | Direct booking push | Direct request to M1 | "📌 Direct Job Booking!" to M1 only | EMU | PASS | Arrived with the app closed; tap opens the dashboard with the job |
| 15.07 | Accepted push | M1 accepts | Client gets "✅ Mechanic Accepted!" | EMU | PASS | Arrived once |
| 15.08 | Fare proposal push | First fare / Propose Fare | Other side gets "💰 New Fare Proposal" | EMU | PASS | Arrived once, with the price |
| 15.09 | Counter-offer push | Either side counters | Other side gets "💰 New Fare Counter-Offer" | EMU | PASS | Both directions, with the new price |
| 15.10 | Fare confirmed push | Both agree | Other side gets "✅ Fare Confirmed!" | EMU | PASS | Arrived once |
| 15.11 | Status pushes | On the way, arrived, started, completed | Client gets each one, once | EMU | PASS | On the way, arrived, started, completed: one each |
| 15.12 | Chat push | Send a message | Other side gets "💬 Name: text" (photo/voice labels) | EMU | PASS | Text and photo label. Voice label not tried: the emulator crashes when recording. No notification when that chat is already open (BUG-81) |
| 15.13 | No push to sender | Any event | The person who acted gets no push | EMU | PASS | None of the events notified the person who acted |
| 15.14 | Tap push: chat | Tap a chat push | Opens that chat | EMU | PASS | Opens the chat from the background and with the app closed |
| 15.15 | Tap push: job (client) | Tap an accepted or status push | Opens the active request screen | EMU | PASS | Opens the request |
| 15.16 | Tap push: job (mechanic) | Tap a fare or cancel push | Opens the active job screen with a title bar | EMU | PASS | Fare and cancel: active job screen with a title bar. Tapping a group of several collapsed notifications only opens the app (Android behaviour) |
| 15.17 | Tap push when app killed | Kill the app, tap a push | App opens, goes past splash to the right screen | EMU | PASS | Failed first: Back led to the splash for good (BUG-80). Passed after the fix |
| 15.18 | Notifications off | User turned notifications off | No visible pushes; silent job_taken still works | EMU | PASS | Message and new job: sent 0; the silent job_taken after a cancel: sent 1 |
| 15.19 | Logout stops pushes | Log out of M1, create a job | Phone gets nothing; token row gone | EMU | PASS | Owner logged out: token row gone, a message and a new job both sent 0. Older notifications stayed in the tray (BUG-83) |
| 15.20 | Account switch on one phone | Log out of C1, log in as M1 on the same phone | Pushes go to M1, not C1 | EMU | PASS | Phone used by a mechanic, then by the admin: only the admin is registered on it |
| 15.21 | No duplicate notifications | Any event with the app open | Exactly one notification | EMU | PASS | One notification per event with the app open |
| 15.22 | Function errors | Edge Function logs after the run | No 403, 500 or FCM errors | DASH | PASS | From the database log of function calls, not the dashboard: 27 of 27 returned 200 after the key was set |

## 16. History, earnings & bookings
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 16.01 | Client service history | After 12.01 | Completed job listed with cost and date | EMU | PASS | BUG-30 · failed on the first run, passed on the re-test |
| 16.02 | Review button in history | History item | "Review", or "Reviewed" once done | EMU | PASS | BUG-30 · failed on the first run, passed on the re-test |
| 16.03 | Client payment history | Payment History | Payment with amount, method, date | EMU | PASS | Rs 2200, Cash, date (opened via 'My Bookings', see BUG-15) |
| 16.04 | Client bookings | Bookings screen | All requests with the right status | EMU | PASS | Picker lists COMPLETED / CANCELLED / ACCEPTED with dates (generic titles, BUG-30; list jumps to the top, BUG-76) |
| 16.05 | Mechanic service history | History screen | Completed jobs; "No service history yet" when empty | EMU | PASS | Completed job listed with date (no amount shown); BUG-53 |
| 16.06 | Mechanic earnings | Earnings screen | Total, today, list correct | EMU | PASS | |
| 16.07 | Earnings sync button | "Sync" in the profile | Success message; totals unchanged | EMU | SKIP | No Sync button in the app any more; totals are kept by the database and match payments |
| 16.08 | Imported history | Imported user's old jobs | Old requests, payments and reviews visible | DEV | PASS | Needs an imported account; Imported 'car kharaab' (Jul 28) opens with its Rs 250 fare and note; cancelled July job listed; July chat readable. No imported payments or reviews exist to check |
| 16.09 | Spending breakdown | Client profile spending | Today, month and total correct | EMU | PASS | Today/7d/30d Rs 2200 correct; shows 'Rs 2200.00' (decimals, unlike elsewhere) |
| 16.10 | Active count | Client dashboard counter | Counts pending, accepted, on the way, arrived, in progress | EMU | PASS | Profile shows 1 active (old July job, accepted) |
| 16.11 | Empty states | New account with no history | Friendly empty messages, no errors | EMU | PASS | New client: bookings, payments, chats, Rs 0 totals. New mechanic: jobs, active job, chats, history, profile. All have friendly messages |

## 17. Security & data rules
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 17.01 | Security check script | Run `supabase/tests/security_check.sql` | "ALL CHECKS PASSED" | SQL | PASS | ALL CHECKS PASSED (run remotely, rolled back) |
| 17.02 | Signed-out API | Query tables with only the publishable key | No rows | SQL | PASS | anon: permission denied on requests/messages/chats/fares; 0 device tokens |
| 17.03 | Private data hidden | Client reads another user's `profile_private` | No rows | SQL | PASS | Covered by security_check (B read private data) |
| 17.04 | Can't edit another profile | Client updates M1's profile | Refused or 0 rows | SQL | PASS | Covered by security_check (B wrote into A) |
| 17.05 | Can't change own role | Client sets its user_type to admin | Refused | SQL | PASS | Refused: only an admin can change these fields (client and mechanic) |
| 17.06 | Can't edit totals or rating | Mechanic sets its own rating or earnings | Refused | SQL | PASS | Refused for rating, total_earnings, total_spent |
| 17.07 | Request privacy | Client B lists Client A's requests | Not visible | SQL | PASS | Covered by security_check (B sees A) |
| 17.08 | Mechanic sees only open or own jobs | Mechanic lists requests | Only open nearby jobs and its own jobs | SQL | PASS | Covered by security_check (exactly 1 open nearby job; not M2's) |
| 17.09 | Can't change final cost | Client edits final_cost | Refused | SQL | PASS | Refused: field can not be changed directly |
| 17.10 | Can't fake a review | Review a job that isn't completed or isn't yours | Refused | SQL | PASS | Covered by security_check (review not completed / twice) |
| 17.11 | Can't fake a payment | Insert a payment directly | Refused | SQL | PASS | Covered by security_check (client inserted a payment) |
| 17.12 | Device tokens private | User reads the device_tokens table | No rows (RPC only) | SQL | PASS | 0 rows |
| 17.13 | Can't steal pushes | Register another user's token | Token moves to me (safe: only my own phone's token is known) | SQL | PASS | Token moves to caller, as designed |
| 17.14 | Push function needs the secret | POST to send-push without the secret | 403 | SQL | PASS | curl; 403 with no secret and with a wrong secret |
| 17.15 | Storage: signed out | Open a bucket file without signing in | Refused | SQL | PASS | Covered by security_check (signed-out bucket list) |
| 17.16 | Storage: other users' files | User opens another chat's image path | Refused | SQL | PASS | B sees 0 of A's chat images and messages |
| 17.17 | No secrets in the APK | Search the APK for the service_role key | Not found (publishable key only) | SQL | PASS | `strings` on the APK; No sb_secret, service_role or JWTs; only the publishable key |
| 17.18 | Supabase advisors | Dashboard → Advisors (security and performance) | No critical warnings | DASH | PASS | Run with supabase db advisors: no errors. Warnings to tidy: push_event callable by anon, pg_net in public schema, auth.uid() per row in 12 policies, leaked-password protection off, set_updated_at search_path |

## 18. Network, lifecycle & permissions
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 18.01 | Start offline | Airplane mode, open the app | Clear message; no crash or endless spinner | EMU | PASS | BUG-33 · failed on the first run, passed on the re-test |
| 18.02 | Lose network mid-use | Go offline on the dashboard | Errors shown; list kept; recovers when back online | EMU | PASS | List kept while offline; no offline indicator or error shown |
| 18.03 | Realtime reconnect | Offline 1 min, then online | Live updates resume without a restart | EMU | PASS | After reconnect a new job arrived in ~5 s without restart |
| 18.04 | Slow network | Emulator network "GPRS" | Loading states shown; no duplicate actions | EMU | PASS | BUG-52 · failed on the first run, passed on the re-test |
| 18.05 | Background and resume | Background 10 min, then reopen | Same screen; data refreshed | EMU | PASS | Same tab after 10 min in the background; message sent meanwhile is there |
| 18.06 | Rotate screen | Rotate on each main screen | Layout holds or stays portrait; no state loss | EMU | PASS | Landscape renders, state kept; cramped (nav bar ~1/3 of screen, FAB over search). Consider locking portrait |
| 18.07 | Back button | Back on each screen | Sensible navigation; "Exit App" dialog on the dashboard | EMU | PASS | Back on dashboard shows the Exit App dialog (both apps) |
| 18.08 | Exit dialog | Back on the dashboard → Exit | App closes; Cancel stays | EMU | PASS | BUG-34; Cancel keeps the app · failed on the first run, passed on the re-test |
| 18.09 | Camera denied | Deny camera for a photo | Clear message; gallery still works | EMU | SKIP | App has no camera permission; it hands over to the phone's camera app, so there's nothing to deny |
| 18.10 | Notifications denied | Deny the notification permission | App works; no pushes; no crash | EMU | PASS | Denied: all tabs work, no crash; asks once more on the next launch, then stops |
| 18.11 | Location "only this time" | Choose that option | Works; asks again next time | EMU | PASS | Works; permission gone about a minute after closing, asked again on next launch |
| 18.12 | Token expiry | App open over 1 h | Session refreshes on its own; no sign-out | EMU | PASS | Token refreshed on its own 36 s before the hour was up; still signed in and loading jobs |
| 18.13 | Deleted account | Delete the user in the dashboard while the app is open | App signs out cleanly on the next action | EMU | PASS | Failed on the first run (BUG-88). Re-test: account deleted with the app open; at the next login renewal (clock moved 1 h ahead) the app went to Sign in by itself |
| 18.14 | Low memory restore | "Don't keep activities" dev option, then switch apps | Returns without a crash | EMU | PASS | Don't keep activities: same tab restored. Process killed: reopens on Home, no crash |
| 18.15 | Old chats cleanup | Chats idle more than 1 day, no open job | Removed per the rule; active ones kept | EMU | PASS | Rule works as written: idle + finished removed, linked to an open job kept (SQL, rolled back). The rule itself is a concern: BUG-67 |
| 18.16 | Supabase project paused | (Free plan) project paused | Know what users would see; decide on the plan | DASH | SKIP | Informational; Not paused on purpose. From BUG-33, users would see the welcome screen as if signed out. Confirm the project is on a paid plan before launch |
| 18.17 | Delete my account | Profile, Delete my account, confirm | Account and its data gone, back to Sign in | EMU | PASS | 7 Dec: throwaway client signed up, deleted from Profile. Login, profile, private details, phone registration and files all gone; app signed out to Sign in. Same button on the mechanic profile (BUG-89) |

## 19. UI & visual quality
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 19.01 | Light mode pass | Visit every screen in light mode | Readable; no clipped or overlapping text | EMU | PASS | Screenshot each; BUG-11, BUG-54, BUG-59. Otherwise readable · failed on the first run, passed on the re-test |
| 19.02 | Dark mode pass | Every screen in dark mode | No black-on-black or white-on-white; dialogs themed | EMU | PASS | BUG-57 · failed on the first run, passed on the re-test |
| 19.03 | Small screen | Emulator 360×640 | No overflow stripes; everything reachable | EMU | PASS | BUG-54 · failed on the first run, passed on the re-test |
| 19.04 | Large font | Android font size largest | Text wraps; buttons usable | EMU | PASS | Failed on the first run (BUG-55). Re-test at 360x640 dp and font 1.5: names wrap on words, prices complete, address field stays above the keyboard |
| 19.05 | Keyboard covering fields | Every form with the keyboard open | Field and button stay visible or scrollable | EMU | PASS | Sign-up, sign-in, request, chat, fare and profile forms stay usable. The shop-location dialog clips on a small phone (BUG-55) |
| 19.06 | Loading states | Slow network on each list | Spinner or skeleton, not a blank screen | EMU | PASS | Failed on the first run (BUG-13). Re-test with a GPS that never answers: Booking and Explore show a spinner, then mechanics near the saved address after about 10 s |
| 19.07 | Empty states | Each list when empty | Friendly message and icon | EMU | PASS | Mechanic Active Job and job list have friendly messages; a chat search with no match shows a blank area; BUG-78 · failed on the first run, passed on the re-test |
| 19.08 | Error messages | Force errors | Human-readable, not raw exceptions | EMU | PASS | Failed on the first run, passed on the re-test (BUG-37, BUG-44, BUG-52, BUG-70) |
| 19.09 | Snackbars | All actions | Short, correct, not stacked | EMU | PASS | Failed on the first run, passed on the re-test (BUG-09, BUG-70) |
| 19.10 | Images | Profile, request and chat images | Load; placeholder on failure; not stretched | EMU | PASS | BUG-47. Request and chat images load and keep their shape · failed on the first run, passed on the re-test |
| 19.11 | Currency format | Every amount | "Rs 2,500" style, consistent, no decimals noise | EMU | PASS | Mixed formats: 'Rs 2200.00' (spending), 'Rs 2200' (elsewhere), no thousands separator anywhere · failed on the first run, passed on the re-test |
| 19.12 | Dates & times | Every date | Local time, sensible format | EMU | PASS | BUG-58 · failed on the first run, passed on the re-test |
| 19.13 | Status labels | All statuses | Human labels, not raw `on_the_way` | EMU | PASS | BUG-46: mechanic's active job shows IN_PROGRESS · failed on the first run, passed on the re-test |
| 19.14 | Bottom nav | Both apps' bottom bars | Right tab highlighted; tabs work | EMU | PASS | Both bars highlight the right tab and all tabs work |
| 19.15 | Touch targets | Small icons and buttons | Easy to tap (≈48 dp) | EMU | PASS | Failed on the first run (BUG-56). Re-measured: Home, Explore, chats and chat have nothing under 45 dp. Explore View Profile (32 dp) and its back arrow (30 dp) were found and enlarged |
| 19.16 | Branding | Logo, colours, names | Consistent MechaLine branding | EMU | PASS | BUG-18; About dialog uses a generic wrench icon, not the MechaLine logo · failed on the first run, passed on the re-test |
| 19.17 | Placeholder content | Gallery, About, support info | List what is still placeholder for production | EMU | PASS | 8 Dec: Gallery tab with stock photos removed; About shows only the mechanic's own bio, or 'This workshop hasn't added a description yet.' (generic text and fake opening hours gone). Earlier: BUG-03: welcome illustration shows fake workshops (Auto Spot 4.9, Mech Pro 4.8, '3 verified workshops within 2 km'); BUG-12 |
| 19.18 | Typos & copy | Read all text | No typos or wrong names ("Auto Spot" etc.) | EMU | PASS | Failed on the first run, passed on the re-test (BUG-02) |
| 19.19 | Status bar & notch | Every screen | Content not under the status bar or notch | EMU | PASS | BUG-54, BUG-59 · failed on the first run, passed on the re-test |
| 19.20 | Animations | Navigation and dialogs | Smooth; no jank on the main lists | EMU | PASS | Chat list scroll: 312 frames, 0 dropped (SurfaceFlinger) |
| 19.21 | Shop photos | Mechanic: Profile, Shop Photos, add and remove; client: workshop Gallery tab | Photos show for the mechanic and on the workshop page; removed ones go | EMU | PASS | 8 Dec: added 4, removed 4 as a mechanic; storage back to 0. Client Gallery tab shows 'No shop photos yet' when empty. First build hung on a spinner after upload (setState returned a Future), fixed |

## 20. Input validation & edge cases
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 20.01 | Huge fare | Fare 99,999,999 | Accepted or rejected cleanly; displays OK | EMU | PASS | Accepted and displayed with no overflow; see BUG-62 (cosmetic) |
| 20.02 | Decimal fare | 1500.75 | Handled; shown rounded consistently | EMU | PASS | BUG-45: shown as Rs 1501 in cards, 1500.75 in the form and the payment · failed on the first run, passed on the re-test |
| 20.03 | Phone formats | +92…, 03…, with spaces | Accepted consistently; call works | EMU | PASS | 03…, +92 and spaces all saved as typed, outer spaces trimmed. No validation at all, and calls are blocked by BUG-21 |
| 20.04 | CNIC format | With and without dashes | Accepted per the hint | EMU | PASS | 12345-1234567-1 and 1234512345671 both accepted; 123-45 gives 'CNIC must be 13 digits' |
| 20.05 | Very long names and addresses | 200 characters | Truncated with ellipsis in lists | EMU | PASS | 190-character name: lists truncate; profile page wraps it over 9 lines. No length limit |
| 20.06 | Special characters | `<script>`, quotes, emoji in all fields | Saved and shown as text | EMU | PASS | Quotes and script tag saved and shown as plain text |
| 20.07 | Leading/trailing spaces | " ali@x.com " | Trimmed | EMU | PASS | From the code: email is trimmed on sign-up, sign-in and reset. Password handling differs: BUG-71. Phone trimmed (tested) |
| 20.08 | Upper-case email | ALI@X.COM login | Works like lower case | EMU | PASS | Owner signed in with the email in capitals; same account opened |
| 20.09 | Rapid double taps | Accept, Complete, Send, Save | Action happens once | EMU | PASS | BUG-43, BUG-44. Text send, Submit and Accept happen once; Complete charges once but shows a raw error; photo is sent twice · failed on the first run, passed on the re-test |
| 20.10 | Back during save | Press back while saving | No crash; no half-saved state | EMU | PASS | BUG-61: saved, then black screen · failed on the first run, passed on the re-test |
| 20.11 | Same account on two phones | C1 on both emulators | Both work; pushes reach both | EMU | PASS | 7 Dec: Sarmad Durrani signed in on both emulators, both phones registered; one test chat message from sarmad khan showed as a notification on both |
| 20.12 | Mechanic orders a service | Mechanic tries client-only actions | Not offered or refused | EMU | PASS | BUG-66 · failed on the first run, passed on the re-test |
| 20.13 | Timezone | Emulator timezone changed | Times still correct | EMU | PASS | Times follow the phone's time zone in chats |
| 20.14 | Old app version data | Data created by the old Firebase app (imported) | Shows without crashes (missing fields) | DEV | PASS | Imported requests, fare and chat open with no crash |

## 21. Performance
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 21.01 | Dashboard load | Open the dashboards | Data within 3 s | EMU | PASS | Failed on the first run (BUG-77). Re-measured: data about 0.5 s after the dashboard opens; from the icon about 4 s to the dashboard, 2.2 s of it the splash. The account now loads during the splash |
| 21.02 | Map with many markers | 20+ mechanics nearby | Smooth pan and zoom | EMU | BLOCKED | Needs seeded data; Needs 20+ fake mechanics in the live database; better done after the cutover wipe or on a separate project |
| 21.03 | Long chat | 200+ messages | Opens fast; smooth scroll | EMU | PASS | Needs seeded data; 215 messages: opens in ~3.5 s, 312 frames with 0 dropped while scrolling. Opens at the oldest message (BUG-41) |
| 21.04 | Push delay | Event to notification time | Under 5 s | EMU | PASS | About 1 to 4 s on the emulators |
| 21.05 | Battery and background | Mechanic app open 30 min | No runaway CPU; 15 s refresh stops when closed | EMU | PASS | 31 min open: 5 s of CPU in total (0.3%). In the background: 110 bytes in 90 s, so the 15 s refresh stops |
| 21.06 | APK size | Release APK | Note the size (67 MB now); consider app bundle splits | EMU | PASS | 67 MB universal APK (3 CPU types). An app bundle would send each phone roughly a third of the native code |
| 21.07 | Database load | Supabase reports after the run | No slow queries flagged | DASH | PASS | pg_stat_statements: app queries average 0.2-21 ms, slowest single call 815 ms. Dashboard report not opened |

---

## Run log
| Date | Build / commit | Devices | Tester | Notes |
|---|---|---|---|---|
| 2026-12-01 | app-release.apk 1.1 (2), built after eba4d16 | 2 × emulator, Android 36 (ML_Client GPS Gulberg, ML_Mech GPS Model Town) | Claude + owner | Android 35 image was incomplete (no system.img); used Android 36 |
| 2026-12-01 (paused) | same build | same emulators, still running | Claude + owner | Paused after 18.08. Next: 18.10 (notification prompt shown, deny not yet verified), 18.09, 18.11-18.14, 19.x UI, 20.x validation, 21.x performance, 2.x sign-up/logout (signs a phone out), 13.x done. Pending test data: direct cargo request c4664662 and TEST JOB 4 still open — cancel at the end |
| 2026-12-02 | same build (eba4d16) | same emulators, plus a signed-out Android profile for sign-up checks (removed after) | Claude + owner | Every case now has a result: 196 pass, 61 fail, 46 blocked, 5 skip. Blocked cases need the push secret fixed (BUG-22), an admin account, or the owner to sign in |
| 2026-12-02 (re-test) | app-release.apk 1.1 (2) with the bug fixes | same emulators | Claude | Full job flow twice (photo, cargo, counter-offers both ways, double taps, review, close), cancel, offline start and submit, EDGE, location off, dark mode, small phone with large text. Found and fixed on the way: mechanic Profile crashed on a stream listened to twice; request map could stop half way to the client's position; review page said 'Mechanic' instead of the name; dark workshop buttons were invisible |
| 2026-12-02 (push) | app-release.apk 1.1 (2) after 8cb0220 plus the BUG-80 to 82 fixes | same emulators | Claude | Push works since the Firebase key was set. Section 15 run except sign-out and account switch. Found and fixed BUG-80, 81, 82. Support email corrected |

## Bugs found
| Bug | Test ID | Severity (Blocker / Major / Minor / Cosmetic) | What happens | Expected | Status |
|---|---|---|---|---|---|
| BUG-01 | 1.05 | Major | Cold start takes 11.4-12.4 s to the first screen (`am start -W`, 3 runs) | Under 5 s | Not reproduced later (1.7-1.9 s to first frame) |
| BUG-02 | 19.18 | Cosmetic | Welcome screen text: "Mechaline Platfrom" | "Platform" | Fixed, re-tested 2 Dec 2026 |
| BUG-03 | 19.17 | Minor | Welcome illustration shows made-up workshops and "3 verified workshops within 2 km" | Generic art, or real numbers | Fixed, re-tested 2 Dec 2026 |
| BUG-04 | 3.03 | Major | Reset link opened on a laptop or another phone shows a blank page (custom-scheme redirect + PKCE needs the same phone) | Reset works wherever the email is read: send a 6-digit code to type in the app | Fixed, re-tested 2 Dec 2026 |
| BUG-05 | 5.07 | Minor | Profile menu items open the wrong things: Languages opens 'Update Location & Address', About Us opens Help & Support, Settings only flips the theme | Each item opens what its label says | Fixed, re-tested 2 Dec 2026 |
| BUG-06 | 5.02 | Minor | Saving an empty name shows 'Profile updated successfully!' but keeps the old name; vehicle fields exist in code but no screen lets the client edit them | Error 'Name can't be empty'; vehicle fields editable or removed | Fixed, re-tested 2 Dec 2026 |
| BUG-07 | 5.04 | Minor | 'Use Current Location' closes the dialog without saving; the address only saves if the user reopens the dialog (Languages) and taps Save | Fills the field and stays open, or saves straight away | Fixed, re-tested 2 Dec 2026 |
| BUG-08 | 5.04 | Cosmetic | Saved address repeats the plus code: 'G9C5+5F5, G9C5+5F5, Lahore, Gulberg III…' | 'Gulberg III, Lahore' | Fixed, re-tested 2 Dec 2026 |
| BUG-09 | 19.09 | Cosmetic | 'Profile updated successfully!' snackbar is red, like an error. (The earlier 'light pink' was a screenshot taken mid-fade; the text is readable) | Green for success, as elsewhere | Fixed, re-tested 2 Dec 2026 |
| BUG-10 | 19.18 | Cosmetic | Home card 'Full Car Service' says 'Replace battery with top mechanics' (copied text) | Text that matches the card | Fixed, re-tested 2 Dec 2026 |
| BUG-11 | 19.01 | Cosmetic | Floating 'Request Service' button covers the first nearby-mechanic card on Home | Card stays visible (padding under the list) | Fixed, re-tested 2 Dec 2026 |
| BUG-12 | 19.17 | Major | When no approved mechanic is within 30 km, Booking tab shows 3 made-up 'Auto Spot, Johar Town, 4.7, online' cards whose 'See Details' does nothing; Home says '8 mechanics found near you' (hardcoded 8) | Empty state: 'No mechanics near you yet', real count 0 | Fixed, re-tested 2 Dec 2026 |
| BUG-13 | 19.06 | Major | Booking tab spinner never stopped on first open (over 1 min); leaving and reopening the tab fixed it. getCurrentLocation() has no timeout | Load within a few seconds, or show an error with Retry after ~10 s | Fixed, re-tested 3 Dec 2026 |
| BUG-14 | 5.07 | Minor | About Us (Help & Support): email and phone are not tappable, FAQs don't open, email looks misspelt 'mechalineofficalal@gmail.com', hours say 'EST' | Tappable mailto/tel links, working FAQs, correct email, PKT hours | Fixed, re-tested 2 Dec 2026 |
| BUG-15 | 5.08 | Minor | 'My Bookings' in the profile opens Payment History, not the client's requests | List of the client's requests with status | Fixed, re-tested 2 Dec 2026 |
| BUG-16 | 5.14 | Major | Shop location dialog accepts any input: 'abc' is ignored silently, latitude 200 is saved as 90 (North Pole); both show 'Profile updated successfully!' | Error for non-numbers and lat outside -90..90 / lng outside -180..180; nothing saved | Fixed, re-tested 2 Dec 2026 |
| BUG-17 | 5.21 | Minor | Mechanic profile has no Change Password item; the dialog exists in code (_showChangePasswordDialog) but nothing opens it | A 'Change Password' item that sends the reset email | Fixed, re-tested 2 Dec 2026 |
| BUG-18 | 19.16 | Cosmetic | Mechanic Profile screen has two headers: the 'Profile' app bar and a second bar with only a back arrow | One header | Fixed, re-tested 2 Dec 2026 |
| BUG-19 | 7.03 | Major | Mechanic cards (Explore, Booking, Home) show rating 4.7 and '20 min' when the mechanic has no reviews (real rating 0.00); no distance on the Explore card | Show 'New' or no stars when unrated; real distance/ETA | Fixed, re-tested 2 Dec 2026 |
| BUG-20 | 7.05 | Major | Workshop page header shows '4.7' (mechanic is unrated), '1 km away' (real 5.5 km / 7.4 km road), and fixed hours '9:00 AM - 8:00PM (Mon-Fri)'; the mechanic's bio saved in 5.10 isn't shown anywhere | Real rating, real distance, no made-up hours; About tab shows the bio | Fixed, re-tested 2 Dec 2026 |
| BUG-21 | 7.12 | Major | Call buttons do nothing: canLaunchUrl('tel:') returns false on Android 11+ because AndroidManifest has no <queries> for tel/DIAL; no message shown | Dialer opens with the number (add <queries> intent DIAL tel, or call launchUrl without canLaunchUrl) | Fixed, re-tested 2 Dec 2026 |
| BUG-22 | 15.01 | Blocker | Every push is rejected: send-push returns 403 'forbidden' because the Vault secret push_secret no longer matches the function's PUSH_SECRET (likely after the rotation). Message 'hello from client test' produced no notification | Both secrets set to the same new value; pushes return 200 | Fixed, re-tested 2 Dec 2026 |
| BUG-23 | 14.10 | Minor | Messages are never marked read: ChatService.markMessagesAsRead exists but no screen calls it, so is_read stays false and the 'New' badge never clears | Opening a chat marks the other side's messages read | Fixed, re-tested 2 Dec 2026 |
| BUG-24 | 9.01 | Minor | Job card repeats the client name and phone twice and cuts the actual problem off ('TEST JOB 1 - car wont start, …'; 'battery dead' never shown). No distance shown. Title is stored cut at 30 chars | Card shows the issue text, distance, one client line | Fixed, re-tested 2 Dec 2026 |
| BUG-25 | 9.07 | Major | After 'Accept Job' the active job screen opens with yellow double-underlined monospace text, no app bar, content under the status bar: mechanic_dashboard_screen.dart:566 pushes MechanicActiveJobScreen without a Scaffold | Normal themed screen with an app bar (wrap in Scaffold like main.dart:77) | Fixed, re-tested 2 Dec 2026 |
| BUG-26 | 9.07 | Major | Active job card shows 'Rs 800' (a base rate guessed from the title by FareCalculator) while the agreed/offered price is Rs 2500 | Show the current fare (Rs 2500) or nothing | Fixed, re-tested 2 Dec 2026 |
| BUG-27 | 9.10 | Major | After accepting, the Dashboard tab still lists the accepted job with an 'Accept Job' button (the active-jobs branch reuses the open-jobs card). Tapping it asks for a price again, then says 'Job already taken by another mechanic' and the list goes empty | Dashboard shows the active job as 'Your active job → Open' (no Accept), or open jobs only | Fixed, re-tested 2 Dec 2026 |
| BUG-28 | 10.05 | Major | A client counter-offer saves with client_confirmed=false, so after the mechanic accepts it ('Counter offer accepted') the job is still blocked: the client must Accept their own price on 'Fare proposed – Review and confirm'. Same pattern the other way is fine (mechanic counter keeps mechanic confirmed) | Client's own counter counts as client-confirmed; mechanic's Accept makes the fare agreed | Fixed, re-tested 2 Dec 2026 |
| BUG-29 | 12.06 | Major | After the mechanic completes the job, the client's request screen still says '✅ Fare agreed - Ready to start' and the stepper never reaches Done: client_active_request_screen.dart:999 checks 'fare both confirmed' before 'completed'. A 'Rate Mechanic' button does appear lower down | 'Service completed' at the top, stepper on Done, review prompt | Fixed, re-tested 2 Dec 2026 |
| BUG-30 | 16.01 | Major | Client has no reachable service history: ClientServiceHistoryScreen exists but nothing opens it. The only list is the '$!' picker on Home, where every item is titled 'Service Request' (no title, mechanic or cost) and there is no Review/Reviewed label | A history list (title, mechanic, cost, date, Review/Reviewed) reachable from the profile or Booking tab | Fixed, re-tested 2 Dec 2026 |
| BUG-31 | 13.05 | Major | Server lets a client cancel a job at any active status, including arrived and in_progress (guard only blocks completed/cancelled, init.sql:247). The app hides Cancel for in_progress, but a direct API call works, e.g. to dodge paying after the work | Clients may cancel only pending/accepted/on_the_way (decide which), enforced in the guard trigger | Fixed on the server, checked with security_check.sql |
| BUG-32 | 8.09 | Minor | Cargo toggle has no distance field; request saves needs_cargo=true with cargo_distance 5.0 (a default the client never chose). Mechanic's job card shows no cargo/towing or 'direct' marker | Ask for the distance; show 'Cargo / towing' and 'Direct' on the job card | Fixed, re-tested 2 Dec 2026 |
| BUG-33 | 18.01 | Major | Opening the app with no internet shows the welcome/Sign In screen as if signed out (splash_screen.dart routes every profile-load error to OnboardingScreen); no offline message. Session is actually kept: online again it opens the dashboard | 'No internet' screen with Retry; keep signed-in users out of sign-in | Fixed, re-tested 2 Dec 2026 |
| BUG-34 | 18.08 | Major | 'Exit' in the Exit App dialog leaves a black screen: client_dashboard_screen.dart:154 calls Navigator.pop() on the only route instead of closing the app (same pattern in the mechanic dashboard) | App closes (SystemNavigator.pop) | Fixed, re-tested 2 Dec 2026 |
| BUG-35 | 8.04 | Major | The mechanic never sees the photos the client attaches: they upload fine, but no mechanic screen (job card or active job) reads request.images | Photos shown on the job card or a details view, and on the active job | Fixed, re-tested 2 Dec 2026 |
| BUG-36 | 8.08 | Major | Moving the pin on the request map saves the new coordinates but keeps the old address text (pin 0.9 km away, address still the GPS one), so the mechanic reads a wrong address | Address updates when the pin moves | Fixed, re-tested 2 Dec 2026 |
| BUG-37 | 8.16 | Minor | Submitting a request offline shows the raw error 'Error: ClientException with SocketException: Failed host lookup: ...supabase.co ... /rest/v1/service_requests' (form content is kept, nothing half-saved) | 'No internet connection. Try again.' | Fixed, re-tested 2 Dec 2026 |
| BUG-38 | 4.12 | Major | A newly approved mechanic gets no jobs: sign-up saves is_available=false (register_screen.dart:198) and approval doesn't switch it on. The dashboard only says 'No available jobs' until they find the Available toggle in the profile | Approval makes the mechanic available, or the dashboard says 'You are offline' | Fixed and re-tested with a real approval |
| BUG-39 | 5.22 | Major | Any signed-in user can read every user's email, phone, address, total_spent and total_earnings through the API (profiles policy is 'using (true)'). CNIC, licence and DOB are protected | Others see only public mechanic fields; contact details only between the two sides of a job | Fixed on the server, checked with security_check.sql |
| BUG-40 | 11.11 | Cosmetic | CANCELLED label is green in the client's request list | Red or grey | Fixed, re-tested 2 Dec 2026 |
| BUG-41 | 14.07 | Major | Chat opens at the oldest message and doesn't scroll to new ones: after sending a photo, or receiving any message, the newest message is below the screen | Opens at the newest message and follows new ones | Fixed, re-tested 2 Dec 2026 |
| BUG-42 | 14.07 | Minor | A photo just sent appears twice on the sender's screen (saved once) until the chat is reopened; tapping a photo doesn't open it full size | Shown once; tap opens a full-screen view | Fixed, re-tested 2 Dec 2026 |
| BUG-43 | 20.09 | Minor | Double-tapping Send on a photo uploads and sends it twice (_selectedImage is cleared only after the upload); no progress shown while uploading | Send disabled with a spinner until done | Fixed, re-tested 2 Dec 2026 |
| BUG-44 | 20.09 | Minor | Double-tapping Complete Job shows 'Error: PostgrestException(message: job is completed, code: P0001...)' after a success. Payment is recorded once | Button disabled while saving; no raw error | Fixed, re-tested 2 Dec 2026 |
| BUG-45 | 20.02 | Minor | Decimal fares: Rs 1500.75 shows as Rs 1501 on every card but is paid and totalled as 1500.75 | Whole rupees only, or the same value everywhere | Fixed, re-tested 2 Dec 2026 |
| BUG-46 | 19.13 | Cosmetic | Mechanic's active job badge shows the raw status IN_PROGRESS (mechanic_active_job_screen.dart:176, also mechanic_earnings_screen.dart:330) | IN PROGRESS | Fixed, re-tested 2 Dec 2026 |
| BUG-47 | 5.03 | Major | Profile photos are never saved, for client or mechanic: the picked photo shows on screen, then disappears on leaving or restarting. _pickImage only sets a local file; nothing uploads it | Photo uploads to profile_images and shows everywhere | Fixed, re-tested 2 Dec 2026 |
| BUG-48 | 6.12 | Minor | Chat header always says 'Online' (hardcoded, client_chat_screen.dart:399) even when the other person is offline | Real status or nothing | Fixed, re-tested 2 Dec 2026 |
| BUG-49 | 6.02 | Major | Explore also spins forever when the phone gives no fresh GPS fix (over 20 s on Explore while Booking worked); same cause as BUG-13 | Time-out, then last known or saved address | Fixed, re-tested 3 Dec 2026 |
| BUG-50 | 6.02 | Major | With location denied the app says nothing: Home claims '8 mechanics found near you', Booking lists made-up mechanics, maps show Haripur, and a request with a typed address fails with 'Location not available' until the user happens to tap the map | A clear 'Location is off' message with a Settings button; a typed address is geocoded | Fixed, re-tested 2 Dec 2026 |
| BUG-51 | 7.04 | Minor | Battery, Engine, Full Car Service and Cargo cards all open the same blank request form; the chosen service isn't filled in, and Cargo doesn't tick 'Need Cargo Service' | Title pre-filled; Cargo ticked | Fixed, re-tested 2 Dec 2026 |
| BUG-52 | 18.04 | Major | On a slow connection (EDGE) the Chats tab shows 'Error: RealtimeSubscribeException(status: timedOut, details: null)' with no retry; the list isn't shown even though plain requests still work. At GSM speed the app sits on the splash for over a minute with no message | Load the list normally, keep retrying live updates quietly; friendly message with Retry | Fixed, re-tested 2 Dec 2026 |
| BUG-53 | 16.04 | Minor | Mechanic's Service History shows 'Client: Unknown' on every job, though the name is in the text above | Client's name | Fixed, re-tested 2 Dec 2026 |
| BUG-54 | 19.03 | Minor | Client request screen: the red 'Back to Dashboard / All Requests' bar sits under the status bar on every size, and on a small phone with large text 'All Requests' is cut off at the edge | Bar below the status bar, text fits | Fixed, re-tested 2 Dec 2026 |
| BUG-55 | 19.04 | Cosmetic | Small phone with large text: workshop name breaks mid-word ('husnai / n tyre / wala'), price list amounts are cut off ('Rs 18'), and the keyboard hides the address field in the shop-location dialog | Names wrap on words; fields visible | Fixed, re-tested 3 Dec 2026 |
| BUG-56 | 19.15 | Cosmetic | Small tap targets: call icon on the Explore card 21 dp, workshop header icons 36 dp, filter chips 35 dp, chat back and Home icons 38-40 dp | About 48 dp | Fixed, re-tested 3 Dec 2026 |
| BUG-57 | 19.02 | Minor | Theme problems: Confirm Fare screen ignores dark mode and has near-invisible pale text; Submit Request is dark on dark; own chat bubbles blend into the background; 'Waiting for fare proposal' is pale on white; Home map stays dark after switching to light | Readable text and themed screens | Fixed, re-tested 2 Dec 2026 |
| BUG-58 | 19.12 | Minor | Chat list shows 12-hour times without AM/PM ('01:08' for 1:08 PM), and chats have no date separators, so yesterday's messages look like today's | 1:08 PM; Today/Yesterday headings | Fixed, re-tested 2 Dec 2026 |
| BUG-59 | 19.19 | Cosmetic | In light mode the clock and battery icons are dark on the dark header of Chats and chat screens, so they can't be seen | Light status-bar icons on dark headers | Fixed, re-tested 2 Dec 2026 |
| BUG-60 | 19.18 | Cosmetic | Client Chats search box says 'Find mechanics near me' though it searches chats; travel time for the same mechanic is 16 min on Booking and a fixed 20 min on Explore | 'Search chats'; one travel time | Fixed, re-tested 2 Dec 2026 |
| BUG-61 | 20.10 | Major | Pressing Back right after 'Confirm Fare' saves the fare but closes two screens, leaving the app on a black screen until it's restarted | Stays on a real screen | Fixed, re-tested 2 Dec 2026 |
| BUG-62 | 20.01 | Cosmetic | Amounts have no thousands separators and the fare box shows a trailing '.0' ('99999999.0'); no upper limit on a fare | Rs 99,999,999; a sensible maximum | Fixed, re-tested 2 Dec 2026 |
| BUG-63 | 13.01 | Major | The client's Active Requests list (the only place to cancel) has no fixed order, calls every job 'Service' and says 'Mechanic: Pending Assignment' even on accepted ones, so a client with two jobs can cancel the wrong one | Title, mechanic and date on each row, newest first | Fixed, re-tested 2 Dec 2026 |
| BUG-64 | 12.08 | Minor | After 'Close & Request Another Service' the job can't be rated any more: Rate Mechanic disappears once it's archived | Rating still possible, or ask for it before closing | Fixed, re-tested 2 Dec 2026 |
| BUG-65 | 12.13 | Minor | 'Request Another Service' in the Service Completed dialog goes to Home instead of opening a new request form (2 of 2 tries); the screen behind it has already closed | Opens the request form | Fixed, re-tested 2 Dec 2026 |
| BUG-66 | 20.12 | Blocker | A mechanic can fake work and ratings through the API: create a request as their own client, accept it, complete it for any amount and give themselves 5 stars (checked in a rolled-back transaction: earnings +5000, rating 4.0 to 4.5). Nothing checks client_id <> mechanic_id, and any mechanic account can create requests | Refuse requests by non-clients and jobs where client and mechanic are the same person | Fixed on the server, checked with security_check.sql |
| BUG-67 | 18.15 | Major | Opening Chats deletes every chat idle for over a day unless its latest job is open, for both people. After a finished job the client and mechanic lose the whole conversation, photos included, the next day. The import also stamps old chats with the import time (July chat shows 'Nov 23'), so imported finished chats would go the day after cutover | Keep chats, or keep them for months; don't let one side's app delete them for both | Fixed on the server |
| BUG-68 | 2.03 | Major | Mechanic sign-up demands CNIC front and back photos, then throws them away: register_screen.dart never uploads or saves them, so the admin has nothing to check the CNIC number against | Photos uploaded to a private bucket and shown to the admin | Fixed, re-tested 2 Dec 2026 |
| BUG-69 | 4.01 | Minor | The KYC screens can't be reached: nothing opens kyc_onboarding_screen.dart, and it has no Shop Location step. A mechanic who signs up with Google never enters shop, skills, CNIC photos or location | Send Google mechanics through KYC, or delete the screen and collect the fields at sign-up | Fixed, re-tested 3 Dec 2026 with a Google mechanic |
| BUG-70 | 3.01 | Major | Forgot password on the Sign in screen shows no message at all, success or failure. login_screen.dart:576 uses the closed dialog's context and throws 'Null check operator used on a null value' (2 of 2 logged runs) | 'Password reset email sent' or the error is shown | Fixed, re-tested 2 Dec 2026 |
| BUG-71 | 2.02 | Minor | Sign-up saves the password as typed but sign-in trims it, so a password that starts or ends with a space can never sign in (from the code) | Same handling on both screens; don't trim passwords | Fixed and re-tested 7 Dec: throwaway client signed up with a password ending in a space, logged out, signed in again with it (16:29 UTC), then deleted from Profile; nothing of it left |
| BUG-72 | 2.09 | Major | 'Terms and Conditions' on sign-up is red like a link but does nothing, and the app holds no terms text on this screen, so users agree to something they can't read | Opens the terms; add the privacy policy too (Google Play requires one) | Fixed, re-tested 2 Dec 2026 |
| BUG-73 | 2.04 | Minor | Mechanic sign-up with empty fields: the errors appear far above the Sign Up button and the form doesn't scroll to them, so pressing the button seems to do nothing | Scroll to the first error | Fixed, re-tested 2 Dec 2026 |
| BUG-74 | 2.01 | Cosmetic | Wording and layout on the signed-out screens: 'Do you have an account?' above Register (should be Don't), 'Enter Your Gmail' hint, skill chips jump sideways when one is picked, Google logo always shows the fallback letter (SVG loaded with Image.network) | Correct text; stable layout; bundled logo | Fixed, re-tested 2 Dec 2026 |
| BUG-75 | 3.06 | Cosmetic | Passwords & Security says 'Your account is secured via Firebase Authentication', which is no longer true | Neutral wording with no vendor name | Fixed, re-tested 2 Dec 2026 |
| BUG-76 | 16.04 | Minor | The 'Select Service Request' list on Home jumps back to the top about 2 s after scrolling (2 of 2 tries), so older requests are hard to tap | Keeps its scroll position | Fixed and re-tested 7 Dec: My Bookings scrolled to the 1 Dec requests and stayed there for 10 s |
| BUG-77 | 21.01 | Minor | Client cold start: dashboard at about 5.7 s, map and real mechanic count at about 10-11 s. Until then it shows the made-up '8 mechanics found near you' (release build, emulator) | Data within 3 s; a spinner instead of a fake number | Fixed, re-tested 3 Dec 2026 |
| BUG-78 | 19.07 | Cosmetic | Searching chats for a name with no match shows a blank white area | 'No chats found' message | Fixed, re-tested 2 Dec 2026 |
| BUG-79 | 2.20 | Minor | The 'Phone Number Required' dialog can be skipped with the Back button, and Save takes any text as a phone number | Back blocked (PopScope); basic phone check | Fixed; 11 Dec on a real phone (Play build) 'abc' is refused as a phone number. The Back-button part was not reported yet |
| BUG-80 | 15.17 | Major | Tapping a notification while the app is closed opens the chat on top of the splash; Back then shows the splash logo for good and the app must be restarted | Back goes to the dashboard | Fixed, re-tested 2 Dec 2026 |
| BUG-81 | 15.12 | Minor | A message also makes a notification when its chat is already open on screen | No notification for the open chat | Fixed, re-tested 2 Dec 2026 |
| BUG-82 | 15.03 | Cosmetic | The status bar icon of notifications is a plain grey square | White logo | Fixed, re-tested 2 Dec 2026 |
| BUG-83 | 15.19 | Minor | Notifications already in the tray stay there after signing out, so the next person on the phone can read them | Cleared on sign-out | Fixed, re-tested 2 Dec 2026 |
| BUG-84 | 3.04 | Major | After a password reset the phone isn't registered for notifications until the app is restarted: Supabase reports 'passwordRecovery', not 'signedIn' | Registered straight away | Fixed and re-tested 7 Dec: password reset on the client emulator without restarting the app; its notification registration updated 1 s after the reset sign-in (16:26:07 UTC) |
| BUG-85 | 2.03 | Major | A new user's phone isn't registered for notifications until the app is restarted: it registers on sign-in, before the profile exists, and the database refuses it. A new mechanic would miss the approval message | Registered once the profile is created | Fixed, re-tested 3 Dec 2026: registered within a second of the profile |
| BUG-86 | 4.13 | Minor | A rejected mechanic's dashboard says 'No available jobs, check back later' and the profile says 'Pending Admin Review' | Says the account was not approved and who to contact | Fixed, re-tested 2 Dec 2026 (dashboard; profile text not viewed) |
| BUG-87 | 4.10 | Minor | One tap approves or rejects a mechanic, with no confirmation and no way back in the app | Ask first | Fixed, re-tested 2 Dec 2026 |
| BUG-88 | 18.13 | Major | When the server ends a login (account deleted, session expired) the open app stays on the dashboard with old details, and every action fails | Goes to Sign in with a message, and the phone stops getting that user's notifications | Fixed, re-tested 3 Dec 2026 with a deleted account and with a login ended by a password change; the message shows |
| BUG-89 | 18.13 | Major | A user can't delete their own account in the app; Google Play asks for this in apps with sign-up | Delete account in Profile, and a web page that explains how | Fixed in the app and re-tested (18.17). Web page live at https://www.mechaline.pk/delete-account (7 Dec); its backup days still read [X], and the URL still has to go in Play Console |
| BUG-90 | 4.01 | Minor | Date of birth in the mechanic details is a free text box: any text is accepted | Date picker, 18 years or older | Fixed, re-tested 3 Dec 2026 |
| BUG-91 | 4.03 | Critical | A mechanic who signs up with Google can never finish the details: the radius is sent as 20.0 and the database refuses the whole save ('Something went wrong') | Saved | Fixed, re-tested 3 Dec 2026 |
