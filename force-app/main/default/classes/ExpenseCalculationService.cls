/**
 * @description Smart Expense Tracker & Group Expense Splitter Service.
 *              Handles equal/custom/personal splits, Trip expense totals,
 *              member balances, and greedy minimum-transfer settlement plans.
 */
public with sharing class ExpenseCalculationService {
    public class CustomShareInput {
        @AuraEnabled public Id memberId { get; set; }
        @AuraEnabled public Decimal shareAmount { get; set; }
    }

    public class ExpenseCreateRequest {
        @AuraEnabled public Id tripId { get; set; }
        @AuraEnabled public String title { get; set; }
        @AuraEnabled public String category { get; set; }
        @AuraEnabled public Decimal amount { get; set; }
        @AuraEnabled public Date expenseDate { get; set; }
        @AuraEnabled public Id paidByMemberId { get; set; }
        @AuraEnabled public String splitType { get; set; }
        @AuraEnabled public List<Id> participantMemberIds { get; set; }
        @AuraEnabled public List<CustomShareInput> customShares { get; set; }
        @AuraEnabled public String notes { get; set; }
    }

    public class MemberBalanceDTO {
        @AuraEnabled public Id memberId;
        @AuraEnabled public String memberName;
        @AuraEnabled public Decimal totalPaid;
        @AuraEnabled public Decimal totalShare;
        @AuraEnabled public Decimal netBalance;
    }

    public class SettlementDTO {
        @AuraEnabled public Id fromMemberId;
        @AuraEnabled public String fromMemberName;
        @AuraEnabled public Id toMemberId;
        @AuraEnabled public String toMemberName;
        @AuraEnabled public Decimal amount;
    }

    public class ExpenseSummaryDTO {
        @AuraEnabled public Decimal totalExpenses;
        @AuraEnabled public Decimal tripBudget;
        @AuraEnabled public List<Expense__c> expenses;
        @AuraEnabled public List<Trip_Member__c> members;
        @AuraEnabled public List<MemberBalanceDTO> balances;
        @AuraEnabled public List<SettlementDTO> settlements;
        @AuraEnabled public List<Trip_Payment__c> settledPayments;
    }

    /**
     * @description Bulkified rollup of Expense__c amounts onto Trip__c.Actual_Expense__c.
     */
    public static void recalculateTripTotals(Set<Id> tripIds) {
        if (tripIds == null || tripIds.isEmpty()) {
            return;
        }
        Map<Id, Decimal> totalsByTrip = new Map<Id, Decimal>();
        for (Id tid : tripIds) {
            totalsByTrip.put(tid, 0);
        }

        for (AggregateResult ar : [
            SELECT Trip__c tripId, SUM(Amount__c) totalAmt
            FROM Expense__c
            WHERE Trip__c IN :tripIds
            GROUP BY Trip__c
        ]) {
            Id tid = (Id) ar.get('tripId');
            Decimal total = (Decimal) ar.get('totalAmt');
            totalsByTrip.put(tid, total != null ? total : 0);
        }

        List<Trip__c> updates = new List<Trip__c>();
        for (Trip__c t : [
            SELECT Id, Actual_Expense__c, Budget__c, Over_Budget_Alert_Sent__c
            FROM Trip__c
            WHERE Id IN :tripIds
        ]) {
            Decimal newTotal = totalsByTrip.get(t.Id);
            if (t.Actual_Expense__c != newTotal) {
                Trip__c upd = new Trip__c(Id = t.Id, Actual_Expense__c = newTotal);
                if (t.Budget__c != null && newTotal <= t.Budget__c && t.Over_Budget_Alert_Sent__c == true) {
                    upd.Over_Budget_Alert_Sent__c = false;
                }
                updates.add(upd);
            }
        }

        if (!updates.isEmpty()) {
            update updates;
        }
    }

    @AuraEnabled(cacheable=true)
    public static ExpenseSummaryDTO getExpenseSummary(Id tripId) {
        if (tripId == null) {
            throw new AuraHandledException('Trip ID is required.');
        }

        List<Trip__c> trips = [
            SELECT Id, Budget__c, Actual_Expense__c
            FROM Trip__c
            WHERE Id = :tripId
            WITH USER_MODE
            LIMIT 1
        ];
        if (trips.isEmpty()) {
            throw new AuraHandledException('Trip not found or inaccessible.');
        }

        ExpenseSummaryDTO dto = new ExpenseSummaryDTO();
        dto.tripBudget = trips[0].Budget__c != null ? trips[0].Budget__c : 0;

        dto.expenses = (List<Expense__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, Trip__c, Category__c, Amount__c, Expense_Date__c, Split_Type__c,
                       Paid_By_Member__c, Paid_By_Member__r.Member_Name__c, Notes__c,
                       (SELECT Id, Trip_Member__c, Trip_Member__r.Member_Name__c, Share_Amount__c, Paid_Amount__c, Net_Owed__c, Is_Settled__c
                        FROM Expense_Shares__r)
                FROM Expense__c
                WHERE Trip__c = :tripId
                WITH USER_MODE
                ORDER BY Expense_Date__c DESC, CreatedDate DESC
            ]
        ).getRecords();

        Decimal sumExp = 0;
        for (Expense__c e : dto.expenses) {
            if (e.Amount__c != null) {
                sumExp += e.Amount__c;
            }
        }
        dto.totalExpenses = sumExp.setScale(2);

        dto.members = (List<Trip_Member__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, Member_Name__c, Member_Email__c, Role__c, Invitation_Status__c,
                       Total_Paid__c, Net_Balance__c
                FROM Trip_Member__c
                WHERE Trip__c = :tripId AND Invitation_Status__c != 'Removed' AND Invitation_Status__c != 'Declined'
                WITH USER_MODE
                ORDER BY CreatedDate ASC
            ]
        ).getRecords();

        dto.settledPayments = (List<Trip_Payment__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, Payer_Member__c, Payer_Member__r.Member_Name__c,
                       Payee_Member__c, Payee_Member__r.Member_Name__c,
                       Amount__c, Payment_Method__c, Status__c, Payment_Date__c, Notes__c
                FROM Trip_Payment__c
                WHERE Trip__c = :tripId AND Status__c = 'Settled'
                WITH USER_MODE
                ORDER BY Payment_Date__c DESC NULLS LAST, CreatedDate DESC
            ]
        ).getRecords();

        dto.balances = calculateBalances(dto.members, dto.expenses, dto.settledPayments);
        dto.settlements = computeSettlements(dto.balances);
        return dto;
    }

    @AuraEnabled
    public static Expense__c createExpenseWithSplit(ExpenseCreateRequest request) {
        if (request == null || request.tripId == null || String.isBlank(request.title)) {
            throw new AuraHandledException('Trip and Expense Title are required.');
        }
        if (request.amount == null || request.amount <= 0) {
            throw new AuraHandledException('Expense Amount must be greater than zero.');
        }
        if (!Schema.sObjectType.Expense__c.isCreateable()) {
            throw new AuraHandledException('You do not have permission to create expenses.');
        }

        String splitType = String.isNotBlank(request.splitType) ? request.splitType : 'Equal';
        Date expDate = request.expenseDate != null ? request.expenseDate : Date.today();

        // Resolve participating members
        Map<Id, Decimal> shareByMember = resolveShares(request, splitType);

        Expense__c exp = new Expense__c(
            Trip__c = request.tripId,
            Name = request.title.trim(),
            Category__c = String.isNotBlank(request.category) ? request.category : 'Food & Dining',
            Amount__c = request.amount.setScale(2),
            Expense_Date__c = expDate,
            Paid_By_Member__c = request.paidByMemberId,
            Paid_By_User__c = UserInfo.getUserId(),
            Split_Type__c = splitType,
            Notes__c = request.notes
        );

        Savepoint sp = Database.setSavepoint();
        try {
            SObjectAccessDecision expDec = Security.stripInaccessible(
                AccessType.CREATABLE,
                new List<Expense__c>{ exp }
            );
            insert as user expDec.getRecords();
            Expense__c savedExp = (Expense__c) expDec.getRecords()[0];

            if (!shareByMember.isEmpty() && Schema.sObjectType.Expense_Share__c.isCreateable()) {
                List<Expense_Share__c> shares = new List<Expense_Share__c>();
                for (Id mId : shareByMember.keySet()) {
                    Decimal paidAmt = (mId == request.paidByMemberId) ? request.amount.setScale(2) : 0;
                    shares.add(new Expense_Share__c(
                        Expense__c = savedExp.Id,
                        Trip_Member__c = mId,
                        Share_Amount__c = shareByMember.get(mId),
                        Paid_Amount__c = paidAmt,
                        Is_Settled__c = false
                    ));
                }
                SObjectAccessDecision shareDec = Security.stripInaccessible(AccessType.CREATABLE, shares);
                insert as user shareDec.getRecords();
            }

            syncMemberBalancesForTrip(request.tripId);
            return savedExp;
        } catch (Exception e) {
            Database.rollback(sp);
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled
    public static Trip_Payment__c recordSettlement(
        Id tripId,
        Id fromMemberId,
        Id toMemberId,
        Decimal amount,
        String paymentMethod,
        String notes
    ) {
        if (tripId == null || fromMemberId == null || toMemberId == null || amount == null || amount <= 0) {
            throw new AuraHandledException('Trip, payer, payee, and positive amount are required.');
        }
        if (!Schema.sObjectType.Trip_Payment__c.isCreateable()) {
            throw new AuraHandledException('You do not have permission to record settlement entries.');
        }

        Trip_Payment__c payment = new Trip_Payment__c(
            Trip__c = tripId,
            Payer_Member__c = fromMemberId,
            Payee_Member__c = toMemberId,
            Amount__c = amount.setScale(2),
            Payment_Method__c = String.isNotBlank(paymentMethod) ? paymentMethod : 'Simulated Record',
            Status__c = 'Settled',
            Payment_Date__c = Datetime.now(),
            Reference_Number__c = 'STL-' + String.valueOf(Math.abs(Crypto.getRandomInteger())).leftPad(6, '0').substring(0, 6),
            Notes__c = String.isNotBlank(notes) ? notes : 'Group expense settlement ledger entry (no live bank transfer).'
        );

        try {
            SObjectAccessDecision dec = Security.stripInaccessible(
                AccessType.CREATABLE,
                new List<Trip_Payment__c>{ payment }
            );
            insert as user dec.getRecords();
            syncMemberBalancesForTrip(tripId);
            return (Trip_Payment__c) dec.getRecords()[0];
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }
    }

    @AuraEnabled
    public static void deleteExpense(Id expenseId) {
        if (expenseId == null) {
            throw new AuraHandledException('Expense ID is required.');
        }
        if (!Schema.sObjectType.Expense__c.isDeletable()) {
            throw new AuraHandledException('You do not have permission to delete expenses.');
        }
        Expense__c exp = [SELECT Id, Trip__c FROM Expense__c WHERE Id = :expenseId WITH USER_MODE LIMIT 1];
        Id tripId = exp.Trip__c;
        delete as user exp;
        syncMemberBalancesForTrip(tripId);
    }

    private static Map<Id, Decimal> resolveShares(ExpenseCreateRequest request, String splitType) {
        Map<Id, Decimal> shares = new Map<Id, Decimal>();
        Decimal total = request.amount.setScale(2);

        if (splitType == 'Personal') {
            if (request.paidByMemberId != null) {
                shares.put(request.paidByMemberId, total);
            }
            return shares;
        }

        if (splitType == 'Custom') {
            if (request.customShares == null || request.customShares.isEmpty()) {
                throw new AuraHandledException('Custom shares are required when Split Type is Custom.');
            }
            Decimal customSum = 0;
            for (CustomShareInput cs : request.customShares) {
                if (cs.memberId == null || cs.shareAmount == null || cs.shareAmount < 0) {
                    throw new AuraHandledException('Custom share amounts cannot be negative.');
                }
                Decimal rounded = cs.shareAmount.setScale(2);
                shares.put(cs.memberId, rounded);
                customSum += rounded;
            }
            if (Math.abs(customSum - total) > 0.05) {
                throw new AuraHandledException(
                    'Custom split shares (' + customSum + ') must equal the total expense (' + total + ').'
                );
            }
            return shares;
        }

        // Equal split with exact cent distribution
        List<Id> participants = new List<Id>();
        if (request.participantMemberIds != null && !request.participantMemberIds.isEmpty()) {
            participants.addAll(request.participantMemberIds);
        } else {
            for (Trip_Member__c m : [
                SELECT Id
                FROM Trip_Member__c
                WHERE Trip__c = :request.tripId
                  AND Invitation_Status__c != 'Removed'
                  AND Invitation_Status__c != 'Declined'
                ORDER BY CreatedDate ASC
            ]) {
                participants.add(m.Id);
            }
        }

        if (participants.isEmpty()) {
            if (request.paidByMemberId != null) {
                shares.put(request.paidByMemberId, total);
            }
            return shares;
        }

        Integer count = participants.size();
        Long totalCents = (total * 100).round();
        Long baseCents = totalCents / count;
        Long remainderCents = Math.mod(totalCents, count);

        for (Integer i = 0; i < count; i++) {
            Long cents = baseCents + (i < remainderCents ? 1 : 0);
            shares.put(participants[i], Decimal.valueOf(cents) / 100);
        }
        return shares;
    }

    public static List<MemberBalanceDTO> calculateBalances(
        List<Trip_Member__c> members,
        List<Expense__c> expenses,
        List<Trip_Payment__c> settledPayments
    ) {
        Map<Id, MemberBalanceDTO> byMember = new Map<Id, MemberBalanceDTO>();
        for (Trip_Member__c m : members) {
            MemberBalanceDTO b = new MemberBalanceDTO();
            b.memberId = m.Id;
            b.memberName = String.isNotBlank(m.Member_Name__c) ? m.Member_Name__c : m.Name;
            b.totalPaid = 0;
            b.totalShare = 0;
            b.netBalance = 0;
            byMember.put(m.Id, b);
        }

        for (Expense__c exp : expenses) {
            if (exp.Paid_By_Member__c != null && byMember.containsKey(exp.Paid_By_Member__c) && exp.Amount__c != null) {
                byMember.get(exp.Paid_By_Member__c).totalPaid += exp.Amount__c;
            }
            if (exp.Expense_Shares__r != null) {
                for (Expense_Share__c s : exp.Expense_Shares__r) {
                    if (s.Trip_Member__c != null && byMember.containsKey(s.Trip_Member__c) && s.Share_Amount__c != null) {
                        byMember.get(s.Trip_Member__c).totalShare += s.Share_Amount__c;
                    }
                }
            }
        }

        if (settledPayments != null) {
            for (Trip_Payment__c p : settledPayments) {
                if (p.Amount__c == null) continue;
                if (p.Payer_Member__c != null && byMember.containsKey(p.Payer_Member__c)) {
                    byMember.get(p.Payer_Member__c).totalPaid += p.Amount__c;
                }
                if (p.Payee_Member__c != null && byMember.containsKey(p.Payee_Member__c)) {
                    byMember.get(p.Payee_Member__c).totalPaid -= p.Amount__c;
                }
            }
        }

        for (MemberBalanceDTO b : byMember.values()) {
            b.totalPaid = b.totalPaid.setScale(2);
            b.totalShare = b.totalShare.setScale(2);
            b.netBalance = (b.totalPaid - b.totalShare).setScale(2);
        }
        return byMember.values();
    }

    public static List<SettlementDTO> computeSettlements(List<MemberBalanceDTO> balances) {
        List<MemberBalanceDTO> creditors = new List<MemberBalanceDTO>();
        List<MemberBalanceDTO> debtors = new List<MemberBalanceDTO>();
        Map<Id, Decimal> remaining = new Map<Id, Decimal>();

        for (MemberBalanceDTO b : balances) {
            if (b.netBalance > 0.01) {
                creditors.add(b);
                remaining.put(b.memberId, b.netBalance);
            } else if (b.netBalance < -0.01) {
                debtors.add(b);
                remaining.put(b.memberId, -b.netBalance);
            }
        }

        List<SettlementDTO> plan = new List<SettlementDTO>();
        Integer cIdx = 0;
        Integer dIdx = 0;
        while (cIdx < creditors.size() && dIdx < debtors.size()) {
            MemberBalanceDTO cred = creditors[cIdx];
            MemberBalanceDTO debt = debtors[dIdx];
            Decimal credAmt = remaining.get(cred.memberId);
            Decimal debtAmt = remaining.get(debt.memberId);
            Decimal transfer = Math.min(credAmt, debtAmt).setScale(2);

            if (transfer > 0) {
                SettlementDTO st = new SettlementDTO();
                st.fromMemberId = debt.memberId;
                st.fromMemberName = debt.memberName;
                st.toMemberId = cred.memberId;
                st.toMemberName = cred.memberName;
                st.amount = transfer;
                plan.add(st);
            }

            credAmt = (credAmt - transfer).setScale(2);
            debtAmt = (debtAmt - transfer).setScale(2);
            remaining.put(cred.memberId, credAmt);
            remaining.put(debt.memberId, debtAmt);

            if (credAmt <= 0.01) cIdx++;
            if (debtAmt <= 0.01) dIdx++;
        }
        return plan;
    }

    private static void syncMemberBalancesForTrip(Id tripId) {
        if (tripId == null || !Schema.sObjectType.Trip_Member__c.isUpdateable()) {
            return;
        }
        List<Trip_Member__c> members = [
            SELECT Id, Name, Member_Name__c, Total_Paid__c, Net_Balance__c
            FROM Trip_Member__c
            WHERE Trip__c = :tripId
            WITH USER_MODE
        ];
        List<Expense__c> expenses = [
            SELECT Id, Amount__c, Paid_By_Member__c,
                   (SELECT Id, Trip_Member__c, Share_Amount__c FROM Expense_Shares__r)
            FROM Expense__c
            WHERE Trip__c = :tripId
            WITH USER_MODE
        ];
        List<Trip_Payment__c> settled = [
            SELECT Id, Payer_Member__c, Payee_Member__c, Amount__c
            FROM Trip_Payment__c
            WHERE Trip__c = :tripId AND Status__c = 'Settled'
            WITH USER_MODE
        ];
        List<MemberBalanceDTO> balances = calculateBalances(members, expenses, settled);
        List<Trip_Member__c> updates = new List<Trip_Member__c>();
        for (MemberBalanceDTO b : balances) {
            updates.add(new Trip_Member__c(
                Id = b.memberId,
                Total_Paid__c = b.totalPaid,
                Net_Balance__c = b.netBalance
            ));
        }
        if (!updates.isEmpty()) {
            update as user updates;
        }
    }
}
