# TripSphere 360 — Entity Relationship Diagram (ERD)

This Entity Relationship Diagram documents all **12 custom objects**, **1 Platform Event**, **standard Salesforce objects** (`Account`, `Contact`, `Case`, `User`, `ContentDocument`, `ContentDocumentLink`), fields, and Master-Detail / Lookup relationships implemented in `force-app/main/default/objects/`.

```mermaid
erDiagram
    Account {
        id Id PK
        string Name
    }

    User {
        id Id PK
        string Name
        string Email
    }

    Contact {
        id Id PK
        id AccountId FK
        string Name
        picklist Preferred_Travel_Category__c
        string Home_City__c
        picklist Loyalty_Tier__c
        date Passport_Expiry_Date__c
    }

    Destination__c {
        id Id PK
        string Name
        string City__c
        string Country__c
        picklist Region__c
        picklist Category__c
        picklist Best_Season__c
        picklist Ideal_Weather__c
        currency Estimated_Daily_Cost__c
        currency Estimated_Cost__c
        number Popularity_Score__c
        checkbox Is_Popular__c
        checkbox Is_Active__c
        url Image_URL__c
        number Latitude__c
        number Longitude__c
        multipicklist Travel_Interests__c
        phone Emergency_Helpline__c
        textarea Emergency_Notes__c
        longtextarea Recommended_Activities__c
        longtextarea Description__c
    }

    Travel_Package__c {
        id Id PK
        string Name
        id Destination__c FK "MasterDetail"
        picklist Category__c
        number Duration_Days__c
        currency Base_Price__c
        number Max_Travellers__c
        checkbox Is_Active__c
        longtextarea Inclusions__c
        longtextarea Description__c
    }

    Trip__c {
        id Id PK
        string Name
        id Destination__c FK "Lookup"
        id Travel_Package__c FK "Lookup"
        id Primary_Traveller__c FK "Lookup(Contact)"
        id Account__c FK "Lookup"
        id Travel_Agent__c FK "Lookup(User)"
        picklist Status__c
        date Start_Date__c
        date End_Date__c
        number Duration_Days__c
        currency Budget__c
        currency Actual_Expense__c
        summary Total_Logged_Expenses__c
        summary Total_Confirmed_Bookings__c
        formula Budget_Remaining__c
        formula Budget_Utilization_Pct__c
        formula Is_Over_Budget__c
        number Number_of_Travellers__c
        string Starting_Location__c
        multipicklist Travel_Preferences__c
        picklist Weather_Preference__c
        checkbox Is_Group_Trip__c
        checkbox Over_Budget_Alert_Sent__c
        textarea Cancellation_Reason__c
        longtextarea Description__c
    }

    Trip_Member__c {
        id Id PK
        autonumber Name
        id Trip__c FK "MasterDetail"
        id User__c FK "Lookup"
        id Contact__c FK "Lookup"
        id Preferred_Destination__c FK "Lookup(Destination__c)"
        string Member_Name__c
        email Member_Email__c
        picklist Role__c
        picklist Invitation_Status__c
        currency Total_Paid__c
        currency Net_Balance__c
        textarea Notes__c
    }

    Itinerary__c {
        id Id PK
        string Name
        id Trip__c FK "MasterDetail"
        number Day_Number__c
        date Itinerary_Date__c
        string Title__c
        currency Daily_Budget__c
        summary Estimated_Day_Cost__c
        longtextarea Summary__c
    }

    Activity__c {
        id Id PK
        string Name
        id Itinerary__c FK "MasterDetail"
        id Trip__c FK "Lookup"
        picklist Category__c
        date Activity_Date__c
        time Start_Time__c
        time End_Time__c
        number Sequence_Order__c
        string Location_Name__c
        number Latitude__c
        number Longitude__c
        currency Estimated_Cost__c
        picklist Status__c
        checkbox Is_Alternative__c
        number Vote_Count__c
        longtextarea Voted_By_User_Ids__c
        longtextarea Description__c
    }

    Booking__c {
        id Id PK
        autonumber Name
        id Trip__c FK "MasterDetail"
        id Traveller__c FK "Lookup(Contact)"
        picklist Booking_Type__c
        string Provider_Name__c
        string Booking_Reference__c
        picklist Status__c
        checkbox Is_Simulated__c
        date Booking_Date__c
        datetime Check_In_Date__c
        datetime Check_Out_Date__c
        currency Amount__c
        longtextarea Confirmation_Notes__c
        textarea Cancellation_Reason__c
        longtextarea Status_History__c
    }

    Expense__c {
        id Id PK
        string Name
        id Trip__c FK "MasterDetail"
        picklist Category__c
        currency Amount__c
        date Expense_Date__c
        id Paid_By_Member__c FK "Lookup(Trip_Member__c)"
        id Paid_By_User__c FK "Lookup(User)"
        picklist Split_Type__c
        id Booking__c FK "Lookup"
        textarea Notes__c
    }

    Expense_Share__c {
        id Id PK
        autonumber Name
        id Expense__c FK "MasterDetail"
        id Trip_Member__c FK "Lookup(Restrict)"
        currency Share_Amount__c
        currency Paid_Amount__c
        formula Net_Owed__c
        checkbox Is_Settled__c
    }

    Trip_Payment__c {
        id Id PK
        autonumber Name
        id Trip__c FK "Lookup(Required)"
        id Booking__c FK "Lookup"
        id Expense_Share__c FK "Lookup"
        id Payer_Member__c FK "Lookup(Trip_Member__c)"
        id Payee_Member__c FK "Lookup(Trip_Member__c)"
        currency Amount__c
        picklist Payment_Method__c
        picklist Status__c
        datetime Payment_Date__c
        string Reference_Number__c
        textarea Notes__c
    }

    Emergency_Contact__c {
        id Id PK
        string Name
        id Trip__c FK "Lookup"
        id Traveller__c FK "Lookup(Contact)"
        picklist Relationship__c
        phone Phone__c
        email Email__c
        checkbox Is_Primary__c
        string Insurance_Policy_Number__c
        textarea Medical_Notes__c
    }

    Travel_Alert__c {
        id Id PK
        autonumber Name
        id Trip__c FK "Lookup"
        id Destination__c FK "Lookup"
        picklist Alert_Type__c
        picklist Severity__c
        string Title__c
        longtextarea Message__c
        checkbox Is_Read__c
        checkbox Is_Demo_Data__c
        datetime Alert_Date__c
    }

    Case {
        id Id PK
        string CaseNumber
        string Subject
        picklist Status
        picklist Priority
        id Trip__c FK "Lookup"
        id Booking__c FK "Lookup"
        picklist Travel_Issue_Category__c
        datetime Escalation_Due_Date__c
        checkbox Is_SOS_Urgent__c
    }

    ContentDocumentLink {
        id Id PK
        id LinkedEntityId FK "Trip__c"
        id ContentDocumentId FK
    }

    ContentDocument {
        id Id PK
        string Title
        string FileExtension
        string Description
    }

    Travel_Alert_Event__e {
        string Trip_Id__c
        string Alert_Type__c
        string Severity__c
        string Title__c
        string Message__c
        string Target_User_Id__c
    }

    Account ||--o{ Contact : "has Contacts"
    Account ||--o{ Trip__c : "Trips"
    Contact ||--o{ Trip__c : "Primary_Traveller__c"
    Contact ||--o{ Trip_Member__c : "Trip_Memberships"
    Contact ||--o{ Booking__c : "Traveller__c"
    Contact ||--o{ Emergency_Contact__c : "Traveller__c"
    User ||--o{ Trip__c : "Travel_Agent__c"
    User ||--o{ Trip_Member__c : "Trip_Memberships"
    User ||--o{ Expense__c : "Paid_By_User__c"

    Destination__c ||--o{ Travel_Package__c : "Master-Detail"
    Destination__c ||--o{ Trip__c : "Destination__c"
    Destination__c ||--o{ Trip_Member__c : "Preferred_Destination__c"
    Destination__c ||--o{ Travel_Alert__c : "Destination__c"
    Travel_Package__c ||--o{ Trip__c : "Travel_Package__c"

    Trip__c ||--o{ Trip_Member__c : "Master-Detail"
    Trip__c ||--o{ Itinerary__c : "Master-Detail"
    Trip__c ||--o{ Activity__c : "Trip_Activities"
    Trip__c ||--o{ Booking__c : "Master-Detail"
    Trip__c ||--o{ Expense__c : "Master-Detail"
    Trip__c ||--o{ Trip_Payment__c : "Trip_Payments"
    Trip__c ||--o{ Emergency_Contact__c : "Emergency_Contacts"
    Trip__c ||--o{ Travel_Alert__c : "Travel_Alerts"
    Trip__c ||--o{ Case : "Support_Cases"
    Trip__c ||--o{ ContentDocumentLink : "Digital Travel Wallet"

    Itinerary__c ||--o{ Activity__c : "Master-Detail"
    Expense__c ||--o{ Expense_Share__c : "Master-Detail"
    Trip_Member__c ||--o{ Expense__c : "Paid_By_Member__c"
    Trip_Member__c ||--o{ Expense_Share__c : "Expense_Shares"
    Trip_Member__c ||--o{ Trip_Payment__c : "Payer_Member__c"
    Trip_Member__c ||--o{ Trip_Payment__c : "Payee_Member__c"
    Booking__c ||--o{ Expense__c : "Booking__c"
    Booking__c ||--o{ Trip_Payment__c : "Booking__c"
    Booking__c ||--o{ Case : "Booking__c"
    Expense_Share__c ||--o{ Trip_Payment__c : "Expense_Share__c"
    ContentDocument ||--o{ ContentDocumentLink : "links"
```

*(Note: `Travel_Alert_Event__e` is a High-Volume Platform Event published asynchronously via `EventBus.publish` and consumed in LWC via `lightning/empApi`, carrying `Trip_Id__c` and `Target_User_Id__c` as text identifiers.)*
