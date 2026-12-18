@IsTest
private class GroupAndExpenseServiceTest {
    @IsTest
    static void testFourFriendsTwelveThousandSplitAndSharing() {
        User organizer = TripSphereTestDataFactory.createTestUser('OrgGrp', 'TripSphere_Traveller');
        User friendB = TripSphereTestDataFactory.createTestUser('FrndB', 'TripSphere_Traveller');
        User outsider = TripSphereTestDataFactory.createTestUser('OutUsr', 'TripSphere_Traveller');
        Destination__c dest;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            dest = TripSphereTestDataFactory.createDestination('Alleppey Backwaters', 'Alappuzha', 'Relaxation', 4500);
        }

        Id tripId;
        Id mA;
        Id mB;
        Id mC;
        Id mD;

        System.runAs(organizer) {
            Trip__c trip = TripService.saveTrip(new Trip__c(
                Name = 'Friends Kerala Retreat',
                Destination__c = dest.Id,
                Start_Date__c = Date.today().addDays(7),
                End_Date__c = Date.today().addDays(10),
                Budget__c = 10000,
                Number_of_Travellers__c = 4,
                Is_Group_Trip__c = true
            ), true);
            tripId = trip.Id;

            List<Trip_Member__c> initialMembers = [SELECT Id FROM Trip_Member__c WHERE Trip__c = :tripId];
            mA = initialMembers[0].Id;

            Trip_Member__c memB = GroupTripService.addOrUpdateMember(new Trip_Member__c(
                Trip__c = tripId,
                User__c = friendB.Id,
                Member_Name__c = 'Friend B',
                Member_Email__c = 'b@test.com',
                Role__c = 'Co-Organizer',
                Invitation_Status__c = 'Accepted'
            ));
            mB = memB.Id;

            Trip_Member__c memC = GroupTripService.addOrUpdateMember(new Trip_Member__c(
                Trip__c = tripId,
                Member_Name__c = 'Friend C',
                Member_Email__c = 'c@test.com',
                Role__c = 'Participant',
                Invitation_Status__c = 'Accepted'
            ));
            mC = memC.Id;

            Trip_Member__c memD = GroupTripService.addOrUpdateMember(new Trip_Member__c(
                Trip__c = tripId,
                Member_Name__c = 'Friend D',
                Member_Email__c = 'd@test.com',
                Role__c = 'Participant',
                Invitation_Status__c = 'Accepted'
            ));
            mD = memD.Id;

            // Vote on destination & activity + exercise workspace query
            GroupTripService.voteForDestination(tripId, dest.Id);
            GroupTripService.GroupWorkspaceDTO groupWs = GroupTripService.getGroupWorkspace(tripId);
            System.assertEquals(4, groupWs.members.size(), 'Workspace should return all 4 members.');
            System.assertEquals(1, groupWs.destinationVotes.size(), 'Workspace should aggregate destination vote.');
            memC.Role__c = 'Viewer';
            GroupTripService.addOrUpdateMember(memC);

            ItineraryService.ItineraryBoardDTO board = ItineraryService.getTripItinerary(tripId);
            ItineraryService.ActivityInput actIn = new ItineraryService.ActivityInput();
            actIn.itineraryId = board.days[0].itinerary.Id;
            actIn.tripId = tripId;
            actIn.name = 'Houseboat Cruise';
            actIn.estimatedCost = 4000;
            ItineraryService.ActivityViewDTO act = ItineraryService.saveActivity(actIn);
            Integer voteCount = GroupTripService.toggleActivityVote(act.id);
            System.assertEquals(1, voteCount);
            Integer unvoteCount = GroupTripService.toggleActivityVote(act.id);
            System.assertEquals(0, unvoteCount, 'Second toggle should remove vote.');

            // 4 friends spend INR 12,000 paid by Organizer (A) -> exceeds 10,000 budget too!
            ExpenseCalculationService.ExpenseCreateRequest req = new ExpenseCalculationService.ExpenseCreateRequest();
            req.tripId = tripId;
            req.title = 'Houseboat & Stay';
            req.category = 'Accommodation';
            req.amount = 12000;
            req.expenseDate = Date.today();
            req.paidByMemberId = mA;
            req.splitType = 'Equal';
            req.participantMemberIds = new List<Id>{ mA, mB, mC, mD };

            Test.startTest();
            ExpenseCalculationService.createExpenseWithSplit(req);
            ExpenseCalculationService.ExpenseSummaryDTO summary = ExpenseCalculationService.getExpenseSummary(tripId);
            System.assertEquals(12000, summary.totalExpenses, 'Total expenses must be 12000.');
            System.assertEquals(3, summary.settlements.size(), 'B, C, and D each owe 3000 to A.');
            for (ExpenseCalculationService.SettlementDTO s : summary.settlements) {
                System.assertEquals(3000, s.amount, 'Each friend owes 3000.');
                System.assertEquals(mA, s.toMemberId, 'All settlements go to Organizer A.');
            }

            // Record settlement from B to A
            ExpenseCalculationService.recordSettlement(tripId, mB, mA, 3000, 'Simulated Record', 'Settled via UPI');
            ExpenseCalculationService.ExpenseSummaryDTO afterSettle = ExpenseCalculationService.getExpenseSummary(tripId);
            System.assertEquals(2, afterSettle.settlements.size(), 'Only C and D should remain.');
            Test.stopTest();

            Trip__c refreshedTrip = [SELECT Actual_Expense__c, Over_Budget_Alert_Sent__c FROM Trip__c WHERE Id = :tripId];
            System.assertEquals(12000, refreshedTrip.Actual_Expense__c, 'Trigger must update Actual_Expense__c.');
            System.assertEquals(true, refreshedTrip.Over_Budget_Alert_Sent__c, 'Over-budget Flow must fire.');
        }

        // Verify Apex Sharing: Friend B CAN read shared trip, Outsider CANNOT
        System.runAs(friendB) {
            List<Trip__c> sharedTrips = [SELECT Id FROM Trip__c WHERE Id = :tripId];
            System.assertEquals(1, sharedTrips.size(), 'Accepted Trip Member must receive Apex Trip__Share access.');
        }
        System.runAs(outsider) {
            List<Trip__c> privateTrips = [SELECT Id FROM Trip__c WHERE Id = :tripId];
            System.assertEquals(0, privateTrips.size(), 'Outsider must NOT see private trip.');
        }

        // Verify share revocation when Friend B is removed (soft-removed due to Expense_Share__c audit history)
        // and hard-delete a member with no expense shares
        System.runAs(organizer) {
            GroupTripService.removeMember(mB);
            Trip_Member__c tempMember = GroupTripService.addOrUpdateMember(new Trip_Member__c(
                Trip__c = tripId,
                Member_Name__c = 'Temp Guest',
                Role__c = 'Viewer',
                Invitation_Status__c = 'Invited'
            ));
            GroupTripService.removeMember(tempMember.Id);
        }
        System.runAs(friendB) {
            List<Trip__c> revokedTrips = [SELECT Id FROM Trip__c WHERE Id = :tripId];
            System.assertEquals(0, revokedTrips.size(), 'Removed member must lose Trip__Share access.');
        }
    }

    @IsTest
    static void testCustomSplitBulkExpensesAndValidation() {
        User traveller = TripSphereTestDataFactory.createTestUser('OrgExp', 'TripSphere_Traveller');
        User voter = TripSphereTestDataFactory.createTestUser('NonMemV', 'TripSphere_Traveller');
        Destination__c vDest;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            vDest = TripSphereTestDataFactory.createDestination('Vote Dest', 'Pune', 'Mountains', 2500);
        }
        System.runAs(traveller) {
            Trip__c trip = TripService.saveTrip(new Trip__c(
                Name = 'Custom Split Trip',
                Start_Date__c = Date.today().addDays(3),
                End_Date__c = Date.today().addDays(5),
                Budget__c = 50000
            ), false);
            Trip_Member__c m1 = [SELECT Id FROM Trip_Member__c WHERE Trip__c = :trip.Id LIMIT 1];
            Trip_Member__c m2 = GroupTripService.addOrUpdateMember(new Trip_Member__c(
                Trip__c = trip.Id,
                Member_Name__c = 'Partner',
                Role__c = 'Participant',
                Invitation_Status__c = 'Accepted'
            ));

            ExpenseCalculationService.ExpenseCreateRequest customReq = new ExpenseCalculationService.ExpenseCreateRequest();
            customReq.tripId = trip.Id;
            customReq.title = 'Dinner';
            customReq.category = 'Food & Dining';
            customReq.amount = 1000;
            customReq.paidByMemberId = m1.Id;
            customReq.splitType = 'Custom';
            ExpenseCalculationService.CustomShareInput s1 = new ExpenseCalculationService.CustomShareInput();
            s1.memberId = m1.Id;
            s1.shareAmount = 700;
            ExpenseCalculationService.CustomShareInput s2 = new ExpenseCalculationService.CustomShareInput();
            s2.memberId = m2.Id;
            s2.shareAmount = 300;
            customReq.customShares = new List<ExpenseCalculationService.CustomShareInput>{ s1, s2 };

            Test.startTest();
            Expense__c saved = ExpenseCalculationService.createExpenseWithSplit(customReq);
            System.assertNotEquals(null, saved.Id);

            // Negative custom mismatch test
            Boolean mismatchCaught = false;
            try {
                s2.shareAmount = 100;
                ExpenseCalculationService.createExpenseWithSplit(customReq);
            } catch (AuraHandledException e) {
                mismatchCaught = true;
            }
            System.assert(mismatchCaught, 'Custom shares not summing to total must fail.');

            ExpenseCalculationService.deleteExpense(saved.Id);
            undelete saved;
            Expense__c undeletedExp = [SELECT Id, Amount__c FROM Expense__c WHERE Id = :saved.Id];
            System.assertEquals(1000, undeletedExp.Amount__c);
            Test.stopTest();

            Trip__c updatedTrip = [SELECT Actual_Expense__c FROM Trip__c WHERE Id = :trip.Id];
            System.assertEquals(1000, updatedTrip.Actual_Expense__c, 'Undeleting expense must restore Actual_Expense__c.');

            // Update expense amount to cover ExpenseTriggerHandler afterUpdate
            undeletedExp.Amount__c = 1500;
            update undeletedExp;
            Trip__c afterUpdateTrip = [SELECT Actual_Expense__c FROM Trip__c WHERE Id = :trip.Id];
            System.assertEquals(1500, afterUpdateTrip.Actual_Expense__c);

            // Verify validation guards on null inputs
            Integer errCount = 0;
            try { GroupTripService.getGroupWorkspace(null); } catch (AuraHandledException e) { errCount++; }
            try { GroupTripService.addOrUpdateMember(null); } catch (AuraHandledException e) { errCount++; }
            try { GroupTripService.removeMember(null); } catch (AuraHandledException e) { errCount++; }
            try { GroupTripService.voteForDestination(null, null); } catch (AuraHandledException e) { errCount++; }
            try { GroupTripService.toggleActivityVote(null); } catch (AuraHandledException e) { errCount++; }
            try { ExpenseCalculationService.getExpenseSummary(null); } catch (AuraHandledException e) { errCount++; }
            try { ExpenseCalculationService.createExpenseWithSplit(null); } catch (AuraHandledException e) { errCount++; }
            try { ExpenseCalculationService.recordSettlement(null, null, null, null, null, null); } catch (AuraHandledException e) { errCount++; }
            try { ExpenseCalculationService.deleteExpense(null); } catch (AuraHandledException e) { errCount++; }
            System.assertEquals(9, errCount, 'All null guards must throw AuraHandledException.');
        }

        // Non-member destination vote auto-joins
        System.runAs(voter) {
            Trip__c vTrip = TripService.saveTrip(new Trip__c(
                Name = 'Vote Trip',
                Start_Date__c = Date.today().addDays(2),
                End_Date__c = Date.today().addDays(4),
                Budget__c = 5000
            ), false);
            delete [SELECT Id FROM Trip_Member__c WHERE Trip__c = :vTrip.Id];
            GroupTripService.voteForDestination(vTrip.Id, vDest.Id);
            System.assertEquals(1, [SELECT COUNT() FROM Trip_Member__c WHERE Trip__c = :vTrip.Id]);
        }
    }
}
