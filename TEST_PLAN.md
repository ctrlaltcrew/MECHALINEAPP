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
| 1 Install & launch | 6 | | | | |
| 2 Sign-up & sign-in | 22 | | | | |
| 3 Password reset | 8 | | | | |
| 4 Mechanic onboarding & approval | 14 | | | | |
| 5 Profiles & settings | 22 | | | | |
| 6 Location & matching | 12 | | | | |
| 7 Explore & workshop page | 16 | | | | |
| 8 Creating a request | 16 | | | | |
| 9 Mechanic job list & accept | 14 | | | | |
| 10 Fare negotiation | 14 | | | | |
| 11 Job progress | 14 | | | | |
| 12 Completion, payment & review | 13 | | | | |
| 13 Cancellation | 9 | | | | |
| 14 Chat | 20 | | | | |
| 15 Push notifications | 22 | | | | |
| 16 History, earnings & bookings | 11 | | | | |
| 17 Security & data rules | 18 | | | | |
| 18 Network, lifecycle & permissions | 16 | | | | |
| 19 UI & visual quality | 20 | | | | |
| 20 Input validation & edge cases | 14 | | | | |
| 21 Performance | 7 | | | | |
| **Total** | **308** | | | | |

---

## 1. Install & launch
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 1.01 | Fresh install | Install APK, open | Splash, then onboarding; no crash | EMU | | |
| 1.02 | App icon & name | Check the launcher | MechaLine icon and name are correct | EMU | | |
| 1.03 | Splash routing (signed out) | Open while signed out | Onboarding screen | EMU | | |
| 1.04 | Splash routing (signed in) | Kill the app and reopen while signed in | Goes straight to the right dashboard for the role | EMU | | |
| 1.05 | Cold start time | Time from tap to first screen | Under 5 s on the emulator | EMU | | |
| 1.06 | Upgrade over old Firebase build | Install the new APK over the Play version | Opens; old session is dropped cleanly, leading to sign-in, not a crash | DEV | | |

## 2. Sign-up & sign-in
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 2.01 | Onboarding screens | Swipe through onboarding | Pages, buttons and text are right; Sign In and Sign Up work | EMU | | |
| 2.02 | Client email sign-up | Register as client with all fields | Account created; lands on client dashboard | EMU | | |
| 2.03 | Mechanic email sign-up | Register as mechanic (shop, experience, skills, CNIC photos) | Account created; mechanic is `pending` | EMU | | |
| 2.04 | Sign-up: empty fields | Submit an empty form | Each required field shows an error; nothing is sent | EMU | | |
| 2.05 | Sign-up: bad email | Enter `abc@` | Email error | EMU | | |
| 2.06 | Sign-up: short password | Enter a 3-character password | Password error | EMU | | |
| 2.07 | Sign-up: passwords differ | Confirm password doesn't match | Mismatch error | EMU | | |
| 2.08 | Sign-up: email already used | Register with C1's email | "An account with this email already exists" | EMU | | |
| 2.09 | Sign-up: terms not ticked | Leave terms unticked | "Please agree to the Terms and Conditions" | EMU | | |
| 2.10 | Mechanic sign-up: no skills | Select no skills | "Please select at least one skill" | EMU | | |
| 2.11 | Mechanic sign-up: no CNIC photos | Skip the CNIC photos | Front and back photo errors | EMU | | |
| 2.12 | Email login | Log in as C1 | Client dashboard | EMU | | |
| 2.13 | Wrong password | Wrong password for C1 | Error mentions "Forgot password"; no crash | EMU | | |
| 2.14 | Unknown email | Log in with an unused email | Clear error message | EMU | | |
| 2.15 | Google sign-in, new user | Google account with no profile | Role picker, phone and optional CNIC; then the dashboard | EMU | | User signs in |
| 2.16 | Google sign-in, existing user | Google account that has a profile | Straight to dashboard | EMU | | |
| 2.17 | Google account chooser | Log out, then tap Google again | Account chooser shows instead of auto-picking | EMU | | |
| 2.18 | Google sign-in cancelled | Back out of the chooser | Returns to login; no error or spinner left behind | EMU | | |
| 2.19 | Imported Google user | Sign in with a Google user from the Firebase import | Links to the imported profile and keeps the history | DEV | | |
| 2.20 | Missing phone prompt | Account with no phone opens the dashboard | "Phone Number Required" dialog; saving works | EMU | | |
| 2.21 | Logout | Profile → Logout → confirm | Back to onboarding or login; reopening the app stays signed out | EMU | | |
| 2.22 | Session survives restart | Sign in, kill the app, reopen after 1 h | Still signed in | EMU | | |

## 3. Password reset
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 3.01 | Request reset from login | Login → Forgot password → email | "Send Reset Link" succeeds with a message | EMU | | |
| 3.02 | Email arrives | Check the inbox | Email from `noreply@mechaline.pk`, with logo and button, not in spam | DEV | | |
| 3.03 | Link opens the app | Tap the button on the phone | App opens with a "Set a new password" dialog | DEV | | |
| 3.04 | Set new password | Enter a new password | Success; login with the new password works and the old one fails | DEV | | |
| 3.05 | Link used twice | Tap the same link again | Clear error, not a broken screen | DEV | | |
| 3.06 | Reset from profile | Profile → Passwords & Security → Reset | "Password reset email sent to …" | EMU | | |
| 3.07 | Reset for unknown email | Enter an email with no account | No crash; doesn't reveal whether the account exists | EMU | | |
| 3.08 | Imported email user | Imported Firebase email user resets and logs in | Sees their old requests and chats | DEV | | |

## 4. Mechanic onboarding & approval
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 4.01 | KYC screens | New mechanic M2 goes through KYC (Personal → Business → Shop Location) | Each step validates; Back and Continue work | EMU | | |
| 4.02 | KYC required fields | Continue with name or CNIC empty | "Please enter your Name and CNIC" | EMU | | |
| 4.03 | KYC saved | Finish KYC and reopen the profile | All values saved; CNIC hidden from other users | EMU | | |
| 4.04 | Pending mechanic sees no jobs | M2 opens the dashboard while a job is open nearby | "No available jobs"; status shown as pending | EMU | | |
| 4.05 | Pending mechanic not on Explore | Client opens Explore near M2's shop | M2 not listed | EMU | | |
| 4.06 | Pending can't accept | M2 calls `accept_request` through the API | Refused: "only approved mechanics" | SQL | | |
| 4.07 | Mechanic can't self-approve | M2 updates its own `approval_status` | Refused by the database | SQL | | |
| 4.08 | Admin login | AD1 logs in | Opens "Pending mechanics" | EMU | | |
| 4.09 | Admin list | Admin views pending mechanics | M2 listed with shop, city, email, phone, CNIC, license | EMU | | |
| 4.10 | Admin approves | Approve M2 | Snackbar; M2 leaves the list | EMU | | |
| 4.11 | Approval push | After 4.10 | M2 gets "🎉 Account Approved" | EMU | | |
| 4.12 | Approved mechanic gets jobs | M2 opens the dashboard | Sees nearby open jobs; listed on Explore | EMU | | |
| 4.13 | Admin rejects | Reject a pending mechanic | "Account Not Approved" push; still no jobs | EMU | | |
| 4.14 | Non-admin can't use admin RPC | Client calls `set_mechanic_approval` | Refused: "admins only" | SQL | | |

## 5. Profiles & settings
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 5.01 | Client profile view | Open the client profile | Name, email, phone, photo, totals correct | EMU | | |
| 5.02 | Client edit profile | Change name, phone, address, vehicle; Save | "Profile updated successfully!"; survives app restart | EMU | | |
| 5.03 | Client profile photo | Change the photo | Uploads and shows after restart | EMU | | |
| 5.04 | Client "Use Current Location" | Tap it in Edit Profile | Fills the address and location from GPS | EMU | | |
| 5.05 | Notifications toggle | Turn notifications off | No visible pushes for this user (see 15.18) | EMU | | |
| 5.06 | Theme toggle (client) | Toggle the theme | Whole app switches dark/light; choice kept after restart | EMU | | |
| 5.07 | Languages / About / Support | Open each menu item | Opens without a crash; support phone and email links work | EMU | | |
| 5.08 | My Bookings from profile | Open My Bookings | Lists the client's requests with the right status | EMU | | |
| 5.09 | Mechanic profile view | Open the mechanic profile | Shop, skills, rating, earnings, approval status correct | EMU | | |
| 5.10 | Mechanic edit profile | Change shop name, bio, experience | Saved; shows on the workshop page | EMU | | |
| 5.11 | Skills dialog | Change skills; Save | Saved; count updates | EMU | | |
| 5.12 | Location dialog: custom coordinates | Enter lat/lng by hand; Save Location | Shop moves; shows at that spot on the client's map | EMU | | |
| 5.13 | Location dialog: GPS | "Use Current GPS Location" | Fills from the emulator GPS | EMU | | |
| 5.14 | Location dialog: bad input | Latitude `abc` or `200` | Error; nothing saved | EMU | | |
| 5.15 | Price list add | Add 3 services with prices; Save | "Price list saved"; shows on the workshop page | EMU | | |
| 5.16 | Price list edit/remove | Remove one and change one | Saved correctly | EMU | | |
| 5.17 | Price list bad rows | Row with no name, or price 0 | Bad row dropped, others saved | EMU | | |
| 5.18 | Price list limit | Add 30 rows | "Add service" disappears at 30 | EMU | | |
| 5.19 | Available/Offline toggle | Mechanic goes Offline | Stops getting jobs and pushes; Explore shows offline | EMU | | |
| 5.20 | Theme toggle (mechanic) | Toggle the theme | Whole app switches | EMU | | |
| 5.21 | Change password (mechanic) | Profile → Change Password | Reset email sent | EMU | | |
| 5.22 | Other user's profile | Client opens a mechanic's full profile | Public info only; no CNIC, license or DOB | EMU | | |

## 6. Location & matching
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 6.01 | Location permission prompt | First request or map open | System prompt; allow works | EMU | | |
| 6.02 | Location denied | Deny location | Clear message; app still usable; manual address possible | EMU | | |
| 6.03 | Fake GPS used | Set the emulator GPS to Gulberg | Request screen shows Gulberg | EMU | | |
| 6.04 | Nearby job shows (≈6 km) | Client in Gulberg requests; M1 shop in Model Town | M1 sees the job live, without a restart | EMU | | |
| 6.05 | Far shop gets nothing | Move M1's shop to Islamabad; new request | M1 doesn't see it | EMU | | |
| 6.06 | 30 km edge | Shop about 29 km away, then about 31 km away | Sees at 29, not at 31 | EMU | | |
| 6.07 | max_distance_km respected | Mechanic radius 5 km, job 6 km away | No push for that mechanic (push uses the radius) | EMU | | |
| 6.08 | Jobs match the shop, not phone GPS | M1's GPS in Islamabad, shop in Model Town | Still sees Gulberg jobs | EMU | | |
| 6.09 | Mechanic with no shop location | Clear the shop location | Only direct requests show; no crash | EMU | | |
| 6.10 | Distance shown | Explore list or map | Distance close to the real value (±0.5 km) | EMU | | |
| 6.11 | Location stays in Pakistan | Map default view | Centred on the user, not 0,0 | EMU | | |
| 6.12 | Online dot | Mechanic app open versus closed for 10+ min | Online, then offline within ~10 min | EMU | | |

## 7. Explore & workshop page
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 7.01 | Map loads | Client dashboard map | Google map renders (API key works); no grey tiles | EMU | | |
| 7.02 | Mechanic markers | Explore near Model Town | M1 marker at the shop | EMU | | |
| 7.03 | Marker tap | Tap the marker | Shop card with name, rating, distance, Call, Chat, View Shop | EMU | | |
| 7.04 | Service categories | Tap Battery / Engine / Full Service / Cargo | Each opens the right flow | EMU | | |
| 7.05 | Workshop page header | View Shop | Name, address, cover image, rating | EMU | | |
| 7.06 | About tab | Open About | Renders (placeholder text is OK for the test build) | EMU | | |
| 7.07 | Services tab: price list | Open Services | "Prices" section with M1's prices; hidden when the list is empty | EMU | | |
| 7.08 | Services tab: checkboxes | Tick services | Ticks show; carried into the request | EMU | | |
| 7.09 | Gallery tab | Open Gallery | Renders (placeholder images are OK for the test build) | EMU | | |
| 7.10 | Reviews tab: real reviews | Open Reviews after 12.08 | Real review: name, stars, comment, "x ago", newest first | EMU | | |
| 7.11 | Reviews tab: none | Mechanic with no reviews | "No reviews yet" | EMU | | |
| 7.12 | Call button | Tap Call | Phone dialer opens with the number | EMU | | |
| 7.13 | Directions | Tap location or directions | Maps opens at the shop | EMU | | |
| 7.14 | Chat Now | Tap Chat | Opens the chat with that mechanic | EMU | | |
| 7.15 | Book from workshop page | Request service from the workshop | Direct request to that mechanic (see 8.10) | EMU | | |
| 7.16 | Rating on map | After a review | Map and card show the new average | EMU | | |

## 8. Creating a request
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 8.01 | Open Request Service | Client taps Request Service | Form with name, phone, location, description, photos | EMU | | |
| 8.02 | Prefilled fields | Open the form | Name and phone prefilled from the profile | EMU | | |
| 8.03 | Submit normal request | Fill in and submit | "Service request submitted successfully!"; shows as pending | EMU | | |
| 8.04 | Photo from gallery | Attach 2 photos from the gallery | Upload works; mechanic sees them | EMU | | |
| 8.05 | Photo from camera | Take Photo | Camera opens; photo attached | DEV | | Emulator camera is fake |
| 8.06 | No photo | Submit without photos | Works | EMU | | |
| 8.07 | Empty description | Submit an empty description | Error; not sent | EMU | | |
| 8.08 | Location picked on map | Move the pin | Request saved at the pin's coordinates | EMU | | |
| 8.09 | Cargo / towing | Cargo request with a distance | needs_cargo and the distance are saved; mechanic sees them | EMU | | |
| 8.10 | Direct request | Book M1 from the workshop page | Only M1 sees it, at any distance | EMU | | |
| 8.11 | Direct request, others blind | M2 (approved, nearby) | Doesn't see M1's direct request | EMU | | |
| 8.12 | Scheduled time | Pick a future time, if the UI offers it | Saved; shown to the mechanic | EMU | | |
| 8.13 | Double-tap submit | Tap Submit twice quickly | Only one request created | EMU | | |
| 8.14 | Active request screen | After submitting | "Waiting for a mechanic to accept" | EMU | | |
| 8.15 | Multiple open requests | Create a second request | Both listed and handled correctly | EMU | | |
| 8.16 | Request while offline | Airplane mode, then submit | Clear error; nothing half-saved | EMU | | |

## 9. Mechanic job list & accept
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 9.01 | Job card content | M1 views the new job | Title, description, client name, distance, address, photos | EMU | | |
| 9.02 | Live arrival | Leave M1's dashboard open; client creates a job | Job appears without a manual refresh | EMU | | |
| 9.03 | Quiet refresh, no flicker | Watch the list for 1 min | No spinner or flicker every 15 s; scroll position kept | EMU | | |
| 9.04 | Price dialog | Tap Accept Job | "Your price for this job" with Rs prefix | EMU | | |
| 9.05 | Price cancel | Cancel the dialog | Nothing happens; job still open | EMU | | |
| 9.06 | Price validation | Enter 0, -5, `abc`, or blank | "Enter a price above 0"; dialog stays open | EMU | | |
| 9.07 | Accept with price | Enter 2500 → Accept | "Job accepted successfully!"; opens the active job | EMU | | |
| 9.08 | Price becomes first fare | After 9.07 | Fare Rs 2500 exists; mechanic side confirmed | EMU | | |
| 9.09 | Client sees the price | Client's active request screen | Shows the Rs 2500 offer, live | EMU | | |
| 9.10 | Job leaves the list | After accepting | Job gone from M1's open list | EMU | | |
| 9.11 | Second mechanic: job taken | M2 has the job open while M1 accepts | Job disappears from M2 at once (push), or within 15 s | EMU | | Needs 3 emulators, or M2 on a phone |
| 9.12 | Second mechanic taps Accept late | M2 accepts after M1 | "Job already taken by another mechanic"; removed | EMU | | Needs a third device |
| 9.13 | Accept race | Two mechanics tap at the same moment | Exactly one wins | SQL | | Two RPC calls at once |
| 9.14 | Only one active job | M1 with an active job opens the dashboard | Active job shown first, consistently | EMU | | |

## 10. Fare negotiation
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 10.01 | Client sees fare offer | After accept | Amount and description; Accept and Counter buttons | EMU | | |
| 10.02 | Client accepts the fare | Client taps Accept | Both confirmed; "Fare agreed – Ready to start" | EMU | | |
| 10.03 | Client counter-offer | Counter Rs 2000 with a reason | "Counter offer sent to mechanic"; mechanic side unconfirmed | EMU | | |
| 10.04 | Mechanic sees counter | M1's job screen | Rs 2000 with Accept and Counter | EMU | | |
| 10.05 | Mechanic accepts counter | M1 accepts | "Counter offer accepted"; both confirmed at Rs 2000 | EMU | | |
| 10.06 | Mechanic counters again | M1 counters Rs 2300 | Client confirmation cleared; client sees 2300 | EMU | | |
| 10.07 | Several rounds | 3 rounds back and forth | Final agreed amount correct on both phones | EMU | | |
| 10.08 | Propose Fare screen | M1 uses Propose Fare manually | Amount + description; "Use Suggested Fare" works | EMU | | |
| 10.09 | Fare validation | Amount 0, blank, or no description | Errors shown; not saved | EMU | | |
| 10.10 | Start locked until agreed | Before both confirm | Start/On the way buttons hidden or disabled with "Waiting for Fare Confirmation" | EMU | | |
| 10.11 | Live updates | Each fare change | Other phone updates without a refresh | EMU | | |
| 10.12 | Fare in chat | Each fare change | System message in chat, if the app sends one | EMU | | |
| 10.13 | Can't confirm for the other side | Client sets `mechanic_confirmed=true` through the API | Refused | SQL | | |
| 10.14 | Outsider can't see the fare | Another client reads the fares table | No rows | SQL | | |

## 11. Job progress
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 11.01 | Buttons after agreement | Fare agreed, status accepted | "I'm On the Way" and "Start Job" | EMU | | |
| 11.02 | On the way | Tap I'm On the Way | Snackbar; status `on_the_way`; buttons become Arrived and Start | EMU | | |
| 11.03 | Client sees on the way | Client screen | "🚗 Mechanic is on the way", live | EMU | | |
| 11.04 | Chat message on the way | Open the chat | "🚗 Mechanic is on the way…" system message | EMU | | |
| 11.05 | Arrived | Tap I've Arrived | Status `arrived`; only Start Job left | EMU | | |
| 11.06 | Client sees arrived | Client screen | "📍 Mechanic has arrived" | EMU | | |
| 11.07 | Start job | Tap Start Job | Status `in_progress`; Complete Job shows | EMU | | |
| 11.08 | Client sees work started | Client screen | "🔧 Work in progress" | EMU | | |
| 11.09 | Skip travel steps | From accepted, tap Start Job directly | Goes to in_progress | EMU | | |
| 11.10 | Client job stays visible | During on_the_way and arrived | Job still on the client's dashboard, bookings and profile (not vanished) | EMU | | |
| 11.11 | Status colours | Each status in client lists | Sensible colour and label (e.g. "ON THE WAY") | EMU | | |
| 11.12 | Customer location from job | Mechanic taps View Location | Maps opens at the client's pin | EMU | | |
| 11.13 | Call client | Mechanic taps call | Dialer with the client's number | EMU | | |
| 11.14 | Client can't move status | Client sets status `in_progress` through the API | Refused | SQL | | |

## 12. Completion, payment & review
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 12.01 | Complete job | Tap Complete Job | "Job completed successfully"; job leaves the active screen | EMU | | |
| 12.02 | Final cost = agreed fare | Check the request row | final_cost equals the agreed fare | SQL | | |
| 12.03 | Payment recorded | Payments table | One cash payment with the right amount | SQL | | |
| 12.04 | Client total spent | Client profile | Increased by the fare | EMU | | |
| 12.05 | Mechanic earnings | Mechanic earnings screen | Increased by the fare; today's total right | EMU | | |
| 12.06 | Client completion screen | Client screen | "Service Completed!" with review prompt | EMU | | |
| 12.07 | Review validation | Submit with no stars or no comment | "Please select a rating" / "Please write a comment" | EMU | | |
| 12.08 | Submit review | 4 stars + comment | "Review submitted successfully!" | EMU | | |
| 12.09 | Rating updates | Mechanic profile and map | New average and review count | EMU | | |
| 12.10 | Only one review | Try reviewing the same job again | Not allowed; shows "Reviewed" | EMU | | |
| 12.11 | Review shows on workshop page | Reviews tab | Review from 12.08 at the top | EMU | | |
| 12.12 | Can't complete twice | Call `complete_request` again | Refused; no second payment | SQL | | |
| 12.13 | Request another service | "Request Another Service" | Opens a new request form | EMU | | |

## 13. Cancellation
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 13.01 | Cancel pending request | Client cancels before anyone accepts | "Request cancelled successfully"; leaves mechanics' lists | EMU | | |
| 13.02 | Cancel removes from mechanic at once | M1 has the job open | Disappears via push, or within 15 s | EMU | | |
| 13.03 | Cancel after accept | Client cancels an accepted job | M1 gets "❌ Job Cancelled"; job leaves M1's active screen | EMU | | |
| 13.04 | Cancel while on the way | Client cancels during on_the_way | Allowed; M1 notified | EMU | | |
| 13.05 | Cancel hidden in progress | Job in_progress | No Cancel button for the client | EMU | | |
| 13.06 | Keep request | Tap Cancel, then "Keep Request" | Nothing changes | EMU | | |
| 13.07 | Can't cancel completed | API cancel on a completed job | Refused | SQL | | |
| 13.08 | Mechanic can't cancel by status | Mechanic sets status `cancelled` through the API | Refused | SQL | | |
| 13.09 | Cancelled job in history | Client history and bookings | Shown as cancelled, not active | EMU | | |

## 14. Chat
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 14.01 | Open chat (client) | From the active request | Chat with M1 opens | EMU | | |
| 14.02 | Open chat (mechanic) | "Chat with Client" | Same chat opens | EMU | | |
| 14.03 | Send text | Client sends "hello" | Appears on both phones in order, live | EMU | | |
| 14.04 | Reply | Mechanic replies | Appears on the client live | EMU | | |
| 14.05 | Emoji & Urdu text | Send "سلام 👋" | Shows correctly on both | EMU | | |
| 14.06 | Long message | 1,000 characters | Wraps; no overflow | EMU | | |
| 14.07 | Send image | Attach from the gallery | Image shows on both; tap to view | EMU | | |
| 14.08 | Voice note | Hold to record and send | Plays on the other phone with the right length | DEV | | Emulator mic is unreliable |
| 14.09 | Mic permission denied | Deny the mic | "Microphone permission is required" | EMU | | |
| 14.10 | Read receipts | Other side opens the chat | Messages marked read | EMU | | |
| 14.11 | Chat list last message | Chats list | Latest message, photo or voice label, time | EMU | | |
| 14.12 | Chat list order | Several chats | Most recent first | EMU | | |
| 14.13 | Unread indicator | New message while on the list | Unread badge or bold | EMU | | |
| 14.14 | System messages | After status changes | Shown in a different style from user messages | EMU | | |
| 14.15 | Same chat reused | Second job between the same pair | Same conversation continues | EMU | | |
| 14.16 | Chat search (mechanic) | "Search client messages" | Filters chats | EMU | | |
| 14.17 | Refresh conversations | Pull or tap refresh | Reloads without duplicates | EMU | | |
| 14.18 | Call from chat | "Call Mechanic" / "Call Client" | Dialer opens | EMU | | |
| 14.19 | Old images after an hour | Reopen a chat after an hour or more | Images still load (new signed URL) | EMU | | |
| 14.20 | Outsider can't read chat | Third user queries the messages | No rows; can't open chat files | SQL | | |

## 15. Push notifications
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 15.01 | Permission prompt | First sign-in on Android 13+ | Notification permission prompt | EMU | | |
| 15.02 | Token saved | After sign-in | Row in `device_tokens` for the user | SQL | | |
| 15.03 | New job push (foreground) | M1 app open; client creates a job | "🔧 New Job Nearby!" banner; list refreshes | EMU | | |
| 15.04 | New job push (background) | M1 app in the background | Notification in the tray | EMU | | |
| 15.05 | New job push (killed) | M1 app swiped away | Notification still arrives | EMU | | |
| 15.06 | Direct booking push | Direct request to M1 | "📌 Direct Job Booking!" to M1 only | EMU | | |
| 15.07 | Accepted push | M1 accepts | Client gets "✅ Mechanic Accepted!" | EMU | | |
| 15.08 | Fare proposal push | First fare / Propose Fare | Other side gets "💰 New Fare Proposal" | EMU | | |
| 15.09 | Counter-offer push | Either side counters | Other side gets "💰 New Fare Counter-Offer" | EMU | | |
| 15.10 | Fare confirmed push | Both agree | Other side gets "✅ Fare Confirmed!" | EMU | | |
| 15.11 | Status pushes | On the way, arrived, started, completed | Client gets each one, once | EMU | | |
| 15.12 | Chat push | Send a message | Other side gets "💬 Name: text" (photo/voice labels) | EMU | | |
| 15.13 | No push to sender | Any event | The person who acted gets no push | EMU | | |
| 15.14 | Tap push: chat | Tap a chat push | Opens that chat | EMU | | |
| 15.15 | Tap push: job (client) | Tap an accepted or status push | Opens the active request screen | EMU | | |
| 15.16 | Tap push: job (mechanic) | Tap a fare or cancel push | Opens the active job screen with a title bar | EMU | | |
| 15.17 | Tap push when app killed | Kill the app, tap a push | App opens, goes past splash to the right screen | EMU | | |
| 15.18 | Notifications off | User turned notifications off | No visible pushes; silent job_taken still works | EMU | | |
| 15.19 | Logout stops pushes | Log out of M1, create a job | Phone gets nothing; token row gone | EMU | | |
| 15.20 | Account switch on one phone | Log out of C1, log in as M1 on the same phone | Pushes go to M1, not C1 | EMU | | |
| 15.21 | No duplicate notifications | Any event with the app open | Exactly one notification | EMU | | |
| 15.22 | Function errors | Edge Function logs after the run | No 403, 500 or FCM errors | DASH | | |

## 16. History, earnings & bookings
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 16.01 | Client service history | After 12.01 | Completed job listed with cost and date | EMU | | |
| 16.02 | Review button in history | History item | "Review", or "Reviewed" once done | EMU | | |
| 16.03 | Client payment history | Payment History | Payment with amount, method, date | EMU | | |
| 16.04 | Client bookings | Bookings screen | All requests with the right status | EMU | | |
| 16.05 | Mechanic service history | History screen | Completed jobs; "No service history yet" when empty | EMU | | |
| 16.06 | Mechanic earnings | Earnings screen | Total, today, list correct | EMU | | |
| 16.07 | Earnings sync button | "Sync" in the profile | Success message; totals unchanged | EMU | | |
| 16.08 | Imported history | Imported user's old jobs | Old requests, payments and reviews visible | DEV | | Needs an imported account |
| 16.09 | Spending breakdown | Client profile spending | Today, month and total correct | EMU | | |
| 16.10 | Active count | Client dashboard counter | Counts pending, accepted, on the way, arrived, in progress | EMU | | |
| 16.11 | Empty states | New account with no history | Friendly empty messages, no errors | EMU | | |

## 17. Security & data rules
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 17.01 | Security check script | Run `supabase/tests/security_check.sql` | "ALL CHECKS PASSED" | SQL | | |
| 17.02 | Signed-out API | Query tables with only the publishable key | No rows | SQL | | |
| 17.03 | Private data hidden | Client reads another user's `profile_private` | No rows | SQL | | |
| 17.04 | Can't edit another profile | Client updates M1's profile | Refused or 0 rows | SQL | | |
| 17.05 | Can't change own role | Client sets its user_type to admin | Refused | SQL | | |
| 17.06 | Can't edit totals or rating | Mechanic sets its own rating or earnings | Refused | SQL | | |
| 17.07 | Request privacy | Client B lists Client A's requests | Not visible | SQL | | |
| 17.08 | Mechanic sees only open or own jobs | Mechanic lists requests | Only open nearby jobs and its own jobs | SQL | | |
| 17.09 | Can't change final cost | Client edits final_cost | Refused | SQL | | |
| 17.10 | Can't fake a review | Review a job that isn't completed or isn't yours | Refused | SQL | | |
| 17.11 | Can't fake a payment | Insert a payment directly | Refused | SQL | | |
| 17.12 | Device tokens private | User reads the device_tokens table | No rows (RPC only) | SQL | | |
| 17.13 | Can't steal pushes | Register another user's token | Token moves to me (safe: only my own phone's token is known) | SQL | | |
| 17.14 | Push function needs the secret | POST to send-push without the secret | 403 | SQL | | curl |
| 17.15 | Storage: signed out | Open a bucket file without signing in | Refused | SQL | | |
| 17.16 | Storage: other users' files | User opens another chat's image path | Refused | SQL | | |
| 17.17 | No secrets in the APK | Search the APK for the service_role key | Not found (publishable key only) | SQL | | `strings` on the APK |
| 17.18 | Supabase advisors | Dashboard → Advisors (security and performance) | No critical warnings | DASH | | |

## 18. Network, lifecycle & permissions
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 18.01 | Start offline | Airplane mode, open the app | Clear message; no crash or endless spinner | EMU | | |
| 18.02 | Lose network mid-use | Go offline on the dashboard | Errors shown; list kept; recovers when back online | EMU | | |
| 18.03 | Realtime reconnect | Offline 1 min, then online | Live updates resume without a restart | EMU | | |
| 18.04 | Slow network | Emulator network "GPRS" | Loading states shown; no duplicate actions | EMU | | |
| 18.05 | Background and resume | Background 10 min, then reopen | Same screen; data refreshed | EMU | | |
| 18.06 | Rotate screen | Rotate on each main screen | Layout holds or stays portrait; no state loss | EMU | | |
| 18.07 | Back button | Back on each screen | Sensible navigation; "Exit App" dialog on the dashboard | EMU | | |
| 18.08 | Exit dialog | Back on the dashboard → Exit | App closes; Cancel stays | EMU | | |
| 18.09 | Camera denied | Deny camera for a photo | Clear message; gallery still works | EMU | | |
| 18.10 | Notifications denied | Deny the notification permission | App works; no pushes; no crash | EMU | | |
| 18.11 | Location "only this time" | Choose that option | Works; asks again next time | EMU | | |
| 18.12 | Token expiry | App open over 1 h | Session refreshes on its own; no sign-out | EMU | | |
| 18.13 | Deleted account | Delete the user in the dashboard while the app is open | App signs out cleanly on the next action | EMU | | |
| 18.14 | Low memory restore | "Don't keep activities" dev option, then switch apps | Returns without a crash | EMU | | |
| 18.15 | Old chats cleanup | Chats idle more than 1 day, no open job | Removed per the rule; active ones kept | EMU | | |
| 18.16 | Supabase project paused | (Free plan) project paused | Know what users would see; decide on the plan | DASH | | Informational |

## 19. UI & visual quality
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 19.01 | Light mode pass | Visit every screen in light mode | Readable; no clipped or overlapping text | EMU | | Screenshot each |
| 19.02 | Dark mode pass | Every screen in dark mode | No black-on-black or white-on-white; dialogs themed | EMU | | |
| 19.03 | Small screen | Emulator 360×640 | No overflow stripes; everything reachable | EMU | | |
| 19.04 | Large font | Android font size largest | Text wraps; buttons usable | EMU | | |
| 19.05 | Keyboard covering fields | Every form with the keyboard open | Field and button stay visible or scrollable | EMU | | |
| 19.06 | Loading states | Slow network on each list | Spinner or skeleton, not a blank screen | EMU | | |
| 19.07 | Empty states | Each list when empty | Friendly message and icon | EMU | | |
| 19.08 | Error messages | Force errors | Human-readable, not raw exceptions | EMU | | Note any raw "Exception:" text |
| 19.09 | Snackbars | All actions | Short, correct, not stacked | EMU | | |
| 19.10 | Images | Profile, request and chat images | Load; placeholder on failure; not stretched | EMU | | |
| 19.11 | Currency format | Every amount | "Rs 2,500" style, consistent, no decimals noise | EMU | | |
| 19.12 | Dates & times | Every date | Local time, sensible format | EMU | | |
| 19.13 | Status labels | All statuses | Human labels, not raw `on_the_way` | EMU | | |
| 19.14 | Bottom nav | Both apps' bottom bars | Right tab highlighted; tabs work | EMU | | |
| 19.15 | Touch targets | Small icons and buttons | Easy to tap (≈48 dp) | EMU | | |
| 19.16 | Branding | Logo, colours, names | Consistent MechaLine branding | EMU | | |
| 19.17 | Placeholder content | Gallery, About, support info | List what is still placeholder for production | EMU | | Removed before production |
| 19.18 | Typos & copy | Read all text | No typos or wrong names ("Auto Spot" etc.) | EMU | | |
| 19.19 | Status bar & notch | Every screen | Content not under the status bar or notch | EMU | | |
| 19.20 | Animations | Navigation and dialogs | Smooth; no jank on the main lists | EMU | | |

## 20. Input validation & edge cases
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 20.01 | Huge fare | Fare 99,999,999 | Accepted or rejected cleanly; displays OK | EMU | | |
| 20.02 | Decimal fare | 1500.75 | Handled; shown rounded consistently | EMU | | |
| 20.03 | Phone formats | +92…, 03…, with spaces | Accepted consistently; call works | EMU | | |
| 20.04 | CNIC format | With and without dashes | Accepted per the hint | EMU | | |
| 20.05 | Very long names and addresses | 200 characters | Truncated with ellipsis in lists | EMU | | |
| 20.06 | Special characters | `<script>`, quotes, emoji in all fields | Saved and shown as text | EMU | | |
| 20.07 | Leading/trailing spaces | " ali@x.com " | Trimmed | EMU | | |
| 20.08 | Upper-case email | ALI@X.COM login | Works like lower case | EMU | | |
| 20.09 | Rapid double taps | Accept, Complete, Send, Save | Action happens once | EMU | | |
| 20.10 | Back during save | Press back while saving | No crash; no half-saved state | EMU | | |
| 20.11 | Same account on two phones | C1 on both emulators | Both work; pushes reach both | EMU | | |
| 20.12 | Mechanic orders a service | Mechanic tries client-only actions | Not offered or refused | EMU | | |
| 20.13 | Timezone | Emulator timezone changed | Times still correct | EMU | | |
| 20.14 | Old app version data | Data created by the old Firebase app (imported) | Shows without crashes (missing fields) | DEV | | |

## 21. Performance
| ID | Test | Steps | Expected | Where | Result | Notes |
|---|---|---|---|---|---|---|
| 21.01 | Dashboard load | Open the dashboards | Data within 3 s | EMU | | |
| 21.02 | Map with many markers | 20+ mechanics nearby | Smooth pan and zoom | EMU | | Needs seeded data |
| 21.03 | Long chat | 200+ messages | Opens fast; smooth scroll | EMU | | Needs seeded data |
| 21.04 | Push delay | Event to notification time | Under 5 s | EMU | | |
| 21.05 | Battery and background | Mechanic app open 30 min | No runaway CPU; 15 s refresh stops when closed | EMU | | |
| 21.06 | APK size | Release APK | Note the size (67 MB now); consider app bundle splits | EMU | | |
| 21.07 | Database load | Supabase reports after the run | No slow queries flagged | DASH | | |

---

## Run log
| Date | Build / commit | Devices | Tester | Notes |
|---|---|---|---|---|
| | | | | |

## Bugs found
| Bug | Test ID | Severity (Blocker / Major / Minor / Cosmetic) | What happens | Expected | Status |
|---|---|---|---|---|---|
| | | | | | |
