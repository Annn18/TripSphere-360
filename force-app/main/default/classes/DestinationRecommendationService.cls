/**
 * @description Transparent rule-based Smart Destination Matchmaker.
 *              Designed behind a RecommendationProvider interface so an external
 *              AI scoring service can be swapped in without changing callers.
 */
public with sharing class DestinationRecommendationService {
    public interface RecommendationProvider {
        List<DestinationMatch> rankDestinations(MatchmakerRequest request, List<Destination__c> candidates);
    }

    public class MatchmakerRequest {
        @AuraEnabled public String startingLocation { get; set; }
        @AuraEnabled public Decimal budget { get; set; }
        @AuraEnabled public Integer durationDays { get; set; }
        @AuraEnabled public Integer travellerCount { get; set; }
        @AuraEnabled public String preferredCategory { get; set; }
        @AuraEnabled public String preferredWeather { get; set; }
        @AuraEnabled public List<String> interests { get; set; }
    }

    public class DestinationMatch implements Comparable {
        @AuraEnabled public Destination__c destination;
        @AuraEnabled public Decimal estimatedBudget;
        @AuraEnabled public Integer suitabilityScore;
        @AuraEnabled public String reason;
        @AuraEnabled public List<String> suggestedActivities;
        @AuraEnabled public List<Travel_Package__c> matchingPackages;
        @AuraEnabled public String engineType;

        public Integer compareTo(Object otherObj) {
            DestinationMatch other = (DestinationMatch) otherObj;
            if (this.suitabilityScore == other.suitabilityScore) {
                Decimal thisPop = this.destination.Popularity_Score__c != null ? this.destination.Popularity_Score__c : 0;
                Decimal otherPop = other.destination.Popularity_Score__c != null ? other.destination.Popularity_Score__c : 0;
                return otherPop > thisPop ? 1 : (otherPop < thisPop ? -1 : 0);
            }
            return other.suitabilityScore - this.suitabilityScore;
        }
    }

    public class RuleBasedRecommendationProvider implements RecommendationProvider {
        public List<DestinationMatch> rankDestinations(MatchmakerRequest request, List<Destination__c> candidates) {
            List<DestinationMatch> matches = new List<DestinationMatch>();
            Integer days = (request.durationDays != null && request.durationDays > 0) ? request.durationDays : 4;
            Integer travellers = (request.travellerCount != null && request.travellerCount > 0) ? request.travellerCount : 1;
            Set<String> requestedInterests = new Set<String>();
            if (request.interests != null) {
                for (String item : request.interests) {
                    if (String.isNotBlank(item)) {
                        requestedInterests.add(item.trim().toLowerCase());
                    }
                }
            }

            for (Destination__c dest : candidates) {
                Integer score = 0;
                List<String> reasons = new List<String>();

                // 1. Category alignment (max 30 points)
                if (String.isNotBlank(request.preferredCategory) && request.preferredCategory != 'All') {
                    if (dest.Category__c == request.preferredCategory) {
                        score += 30;
                        reasons.add('Matches preferred "' + dest.Category__c + '" category (+30)');
                    } else if (request.preferredCategory == 'Budget Travel' && dest.Estimated_Daily_Cost__c != null && dest.Estimated_Daily_Cost__c <= 3500) {
                        score += 18;
                        reasons.add('Low daily cost suits Budget Travel (+18)');
                    }
                } else {
                    score += 15;
                }

                // 2. Budget fit (max 30 points)
                Decimal dailyCost = dest.Estimated_Daily_Cost__c != null
                    ? dest.Estimated_Daily_Cost__c
                    : (dest.Estimated_Cost__c != null ? (dest.Estimated_Cost__c / 4).setScale(2) : 4000);
                Decimal estimatedTripCost = (dailyCost * days * travellers).setScale(2);

                if (request.budget != null && request.budget > 0) {
                    if (estimatedTripCost <= request.budget) {
                        score += 30;
                        reasons.add('Fits within your budget (' + estimatedTripCost.format() + ' est. vs ' + request.budget.format() + ' budget, +30)');
                    } else if (estimatedTripCost <= request.budget * 1.15) {
                        score += 18;
                        reasons.add('Slightly above budget by <=15% (+18)');
                    } else if (estimatedTripCost <= request.budget * 1.30) {
                        score += 8;
                        reasons.add('Stretch budget option (+8)');
                    } else {
                        reasons.add('Exceeds target budget (+0)');
                    }
                } else {
                    score += 15;
                }

                // 3. Weather preference (max 15 points)
                if (String.isNotBlank(request.preferredWeather) && request.preferredWeather != 'All') {
                    if (dest.Ideal_Weather__c == request.preferredWeather) {
                        score += 15;
                        reasons.add('Matches "' + dest.Ideal_Weather__c + '" weather (+15)');
                    } else if (dest.Ideal_Weather__c == 'Mild') {
                        score += 7;
                        reasons.add('Mild adaptable weather (+7)');
                    }
                } else {
                    score += 8;
                }

                // 4. Travel interests overlap (max 15 points)
                if (!requestedInterests.isEmpty() && String.isNotBlank(dest.Travel_Interests__c)) {
                    List<String> destInterests = dest.Travel_Interests__c.split(';');
                    Integer hits = 0;
                    List<String> matchedLabels = new List<String>();
                    for (String di : destInterests) {
                        if (requestedInterests.contains(di.trim().toLowerCase())) {
                            hits++;
                            matchedLabels.add(di.trim());
                        }
                    }
                    if (hits > 0) {
                        Integer interestPts = Math.min(15, (hits * 15) / requestedInterests.size());
                        if (interestPts == 0) {
                            interestPts = 5;
                        }
                        score += interestPts;
                        reasons.add('Matches interests: ' + String.join(matchedLabels, ', ') + ' (+' + interestPts + ')');
                    }
                } else if (requestedInterests.isEmpty()) {
                    score += 8;
                }

                // 5. Popularity & package availability (max 10 points)
                Integer popPts = 0;
                if (dest.Is_Popular__c == true) {
                    popPts += 5;
                }
                List<Travel_Package__c> pkgMatches = new List<Travel_Package__c>();
                if (dest.Travel_Packages__r != null) {
                    for (Travel_Package__c pkg : dest.Travel_Packages__r) {
                        if (pkg.Duration_Days__c == null || Math.abs(Integer.valueOf(pkg.Duration_Days__c) - days) <= 2) {
                            pkgMatches.add(pkg);
                        }
                    }
                    if (!pkgMatches.isEmpty()) {
                        popPts += 5;
                        reasons.add(pkgMatches.size() + ' package(s) fit your ' + days + '-day duration (+5)');
                    }
                }
                score += Math.min(10, popPts);

                if (String.isNotBlank(request.startingLocation)) {
                    reasons.add('Departing from ' + request.startingLocation.trim());
                }

                DestinationMatch m = new DestinationMatch();
                m.destination = dest;
                m.estimatedBudget = estimatedTripCost;
                m.suitabilityScore = Math.min(100, Math.max(0, score));
                m.reason = reasons.isEmpty()
                    ? 'General active destination match based on rule scoring.'
                    : String.join(reasons, ' • ');
                m.suggestedActivities = parseActivities(dest.Recommended_Activities__c);
                m.matchingPackages = pkgMatches;
                m.engineType = 'Rule-Based Apex Engine (AI-Ready Interface)';
                matches.add(m);
            }

            matches.sort();
            return matches;
        }

        private List<String> parseActivities(String rawActivities) {
            List<String> activities = new List<String>();
            if (String.isBlank(rawActivities)) {
                return activities;
            }
            for (String token : rawActivities.split('[\\n,;]+')) {
                String trimmed = token.trim();
                if (String.isNotBlank(trimmed)) {
                    activities.add(trimmed);
                }
            }
            return activities;
        }
    }

    @AuraEnabled
    public static List<DestinationMatch> recommendDestinations(MatchmakerRequest request) {
        if (request == null) {
            throw new AuraHandledException('Matchmaker preferences are required.');
        }
        if (request.durationDays != null && request.durationDays < 1) {
            throw new AuraHandledException('Travel duration must be at least 1 day.');
        }
        if (request.travellerCount != null && request.travellerCount < 1) {
            throw new AuraHandledException('Number of travellers must be at least 1.');
        }
        if (request.budget != null && request.budget < 0) {
            throw new AuraHandledException('Budget cannot be negative.');
        }

        List<Destination__c> candidates = [
            SELECT Id, Name, City__c, Country__c, Region__c, Category__c, Best_Season__c,
                   Ideal_Weather__c, Estimated_Daily_Cost__c, Estimated_Cost__c, Popularity_Score__c,
                   Is_Popular__c, Image_URL__c, Travel_Interests__c, Recommended_Activities__c, Description__c,
                   (SELECT Id, Name, Category__c, Duration_Days__c, Base_Price__c, Max_Travellers__c, Inclusions__c
                    FROM Travel_Packages__r WHERE Is_Active__c = true ORDER BY Base_Price__c ASC)
            FROM Destination__c
            WHERE Is_Active__c = true
            WITH USER_MODE
            LIMIT 100
        ];

        List<Destination__c> accessible = (List<Destination__c>) Security.stripInaccessible(
            AccessType.READABLE,
            candidates
        ).getRecords();

        RecommendationProvider provider = new RuleBasedRecommendationProvider();
        return provider.rankDestinations(request, accessible);
    }
}
