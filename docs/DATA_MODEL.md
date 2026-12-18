# TripSphere 360 — Data Model & Security Model

## 1. Custom Objects (12)

| Object API Name | Label | Sharing Model | Key Relationships & Purpose |
| --- | --- | --- | --- |
| `Destination__c` | Destination | `ReadWrite` | Destination catalog, coordinates, daily/total cost, categories, helplines |
| `Travel_Package__c` | Travel Package | `ControlledByParent` | Master-Detail -> `Destination__c`; curated duration & base price packages |
| `Trip__c` | Trip | `Private` | Lookups -> `Destination__c`, `Travel_Package__c`, `Contact`, `Account`, `User`; Roll-Up Summaries & budget formulas |
| `Trip_Member__c` | Trip Member | `ControlledByParent` | Master-Detail -> `Trip__c`; Lookups -> `User`, `Contact`, `Destination__c` (vote); drives `Trip__Share` |
| `Itinerary__c` | Itinerary | `ControlledByParent` | Master-Detail -> `Trip__c`; daily schedule container + `Estimated_Day_Cost__c` Roll-Up |
| `Activity__c` | Activity | `ControlledByParent` | Master-Detail -> `Itinerary__c`; Lookup -> `Trip__c`; sequence, times, coordinates, votes |
| `Booking__c` | Booking | `ControlledByParent` | Master-Detail -> `Trip__c`; Lookup -> `Contact`; simulated reservation & status audit history |
| `Expense__c` | Expense | `ControlledByParent` | Master-Detail -> `Trip__c`; Lookups -> `Trip_Member__c`, `User`, `Booking__c`; Equal/Custom/Personal split |
| `Expense_Share__c` | Expense Share | `ControlledByParent` | Master-Detail -> `Expense__c`; Lookup -> `Trip_Member__c` (`Restrict` delete); `Net_Owed__c` formula |
| `Trip_Payment__c` | Trip Payment | `Private` | Lookups -> `Trip__c`, `Booking__c`, `Expense_Share__c`, `Trip_Member__c` (payer & payee); avoids colliding with pre-existing org `Payment__c` |
| `Emergency_Contact__c` | Emergency Contact | `Private` | Lookups -> `Trip__c`, `Contact`; emergency contacts, medical notes, insurance policy |
| `Travel_Alert__c` | Travel Alert | `Private` | Lookups -> `Trip__c`, `Destination__c`; Weather, Budget, Booking, Itinerary, Reminder, SOS alerts |

## 2. Standard Object Extensions

- **`Contact`**: `Preferred_Travel_Category__c`, `Home_City__c`, `Loyalty_Tier__c`, `Passport_Expiry_Date__c`
- **`Case`**: `Trip__c`, `Booking__c`, `Travel_Issue_Category__c`, `Escalation_Due_Date__c`, `Is_SOS_Urgent__c`
- **`Account` & `User`**: Standard relationships to `Trip__c`, `Trip_Member__c`, `Case`, and `ContentDocumentLink` (Digital Travel Wallet)

## 3. Platform Event

- **`Travel_Alert_Event__e`**: High-volume Platform Event (`Trip_Id__c`, `Alert_Type__c`, `Severity__c`, `Title__c`, `Message__c`, `Target_User_Id__c`)

## 4. Security & Access Control

- **Role Hierarchy:** `TripSphere_VP_Operations` -> `TripSphere_Travel_Agent` -> `TripSphere_Traveller`
- **OWD & Sharing:** `Trip__c` is `Private`. Peer travellers cannot view other travellers' private trips. Accepted `Trip_Member__c` users automatically receive `Trip__Share` (`Edit` or `Read` via `Trip_Collaborator__c` sharing reason). `Share_Traveller_Trips_With_Agents` shares Traveller-owned trips with Travel Agents.
- **Permission Sets:**
  - `TripSphere_Traveller`
  - `TripSphere_Travel_Agent`
  - `TripSphere_Manager`
  - `TripSphere_Admin`
- **Apex Enforcement:** All UI/controller classes run `with sharing` and enforce CRUD/FLS via `WITH USER_MODE`, `AccessLevel.USER_MODE`, `insert/update/delete as user`, and `Security.stripInaccessible()`.
