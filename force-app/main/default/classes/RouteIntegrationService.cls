/**
 * @description Journey Optimizer & Route Integration Service.
 *              Uses OSRM Named Credential when coordinates & outbound access are available,
 *              with a deterministic Haversine & Nearest-Neighbor optimization fallback.
 */
public with sharing class RouteIntegrationService {
    public class RouteStopDTO {
        @AuraEnabled public Id activityId;
        @AuraEnabled public String title;
        @AuraEnabled public String locationName;
        @AuraEnabled public Integer dayNumber;
        @AuraEnabled public Integer sequenceOrder;
        @AuraEnabled public Decimal latitude;
        @AuraEnabled public Decimal longitude;
        @AuraEnabled public Boolean usesFallbackCoords;
    }

    public class RoutePlanDTO {
        @AuraEnabled public String destinationName;
        @AuraEnabled public String dataSourceLabel;
        @AuraEnabled public Boolean isFallbackMode;
        @AuraEnabled public Decimal currentDistanceKm;
        @AuraEnabled public Decimal optimizedDistanceKm;
        @AuraEnabled public Integer estimatedDurationMinutes;
        @AuraEnabled public List<RouteStopDTO> currentStops;
        @AuraEnabled public List<RouteStopDTO> optimizedStops;
        @AuraEnabled public List<Id> optimizedActivityIds;
        @AuraEnabled public Boolean hasOptimizationImprovement;
    }

    @AuraEnabled(cacheable=true)
    public static RoutePlanDTO getJourneyPlan(Id tripId) {
        if (tripId == null) {
            throw new AuraHandledException('Trip ID is required.');
        }

        List<Trip__c> trips = [
            SELECT Id, Name, Destination__r.Name, Destination__r.City__c,
                   Destination__r.Latitude__c, Destination__r.Longitude__c
            FROM Trip__c
            WHERE Id = :tripId
            WITH USER_MODE
            LIMIT 1
        ];
        if (trips.isEmpty()) {
            throw new AuraHandledException('Trip not found or inaccessible.');
        }
        Trip__c trip = trips[0];

        Decimal baseLat = trip.Destination__r?.Latitude__c != null ? trip.Destination__r.Latitude__c : 28.6139;
        Decimal baseLon = trip.Destination__r?.Longitude__c != null ? trip.Destination__r.Longitude__c : 77.2090;

        List<Activity__c> acts = (List<Activity__c>) Security.stripInaccessible(
            AccessType.READABLE,
            [
                SELECT Id, Name, Location_Name__c, Latitude__c, Longitude__c, Sequence_Order__c,
                       Itinerary__r.Day_Number__c
                FROM Activity__c
                WHERE Trip__c = :tripId AND Is_Alternative__c = false AND Status__c != 'Cancelled'
                WITH USER_MODE
                ORDER BY Itinerary__r.Day_Number__c ASC NULLS LAST, Sequence_Order__c ASC NULLS LAST, CreatedDate ASC
                LIMIT 50
            ]
        ).getRecords();

        RoutePlanDTO plan = new RoutePlanDTO();
        plan.destinationName = trip.Destination__r != null ? trip.Destination__r.Name : trip.Name;
        plan.currentStops = new List<RouteStopDTO>();

        Integer idx = 0;
        for (Activity__c a : acts) {
            RouteStopDTO stop = new RouteStopDTO();
            stop.activityId = a.Id;
            stop.title = a.Name;
            stop.locationName = String.isNotBlank(a.Location_Name__c) ? a.Location_Name__c : plan.destinationName;
            stop.dayNumber = a.Itinerary__r?.Day_Number__c != null ? Integer.valueOf(a.Itinerary__r.Day_Number__c) : 1;
            stop.sequenceOrder = a.Sequence_Order__c != null ? Integer.valueOf(a.Sequence_Order__c) : idx + 1;
            if (a.Latitude__c != null && a.Longitude__c != null) {
                stop.latitude = a.Latitude__c;
                stop.longitude = a.Longitude__c;
                stop.usesFallbackCoords = false;
            } else {
                // Deterministic slight offset around saved destination coordinates for map visualization
                stop.latitude = baseLat + (Decimal.valueOf(Math.mod(idx * 7 + 1, 11) - 5) * 0.012);
                stop.longitude = baseLon + (Decimal.valueOf(Math.mod(idx * 5 + 2, 11) - 5) * 0.012);
                stop.usesFallbackCoords = true;
            }
            plan.currentStops.add(stop);
            idx++;
        }

        if (plan.currentStops.isEmpty()) {
            RouteStopDTO hub = new RouteStopDTO();
            hub.title = plan.destinationName;
            hub.locationName = plan.destinationName;
            hub.dayNumber = 1;
            hub.sequenceOrder = 1;
            hub.latitude = baseLat;
            hub.longitude = baseLon;
            hub.usesFallbackCoords = true;
            plan.currentStops.add(hub);
        }

        plan.optimizedStops = nearestNeighborOrder(plan.currentStops);
        plan.optimizedActivityIds = new List<Id>();
        for (RouteStopDTO s : plan.optimizedStops) {
            if (s.activityId != null) {
                plan.optimizedActivityIds.add(s.activityId);
            }
        }

        // Try external OSRM routing API for real road distance/duration
        Map<String, Decimal> osrm = fetchOsrmMetrics(plan.currentStops);
        if (osrm != null) {
            plan.isFallbackMode = false;
            plan.dataSourceLabel = 'Live Distance & Duration via OSRM Named Credential';
            plan.currentDistanceKm = osrm.get('distanceKm');
            plan.estimatedDurationMinutes = Integer.valueOf(osrm.get('durationMin'));
        } else {
            plan.isFallbackMode = true;
            plan.dataSourceLabel = 'Saved Coordinate Haversine Fallback (External Routing API unavailable)';
            plan.currentDistanceKm = computeTotalHaversineKm(plan.currentStops);
            plan.estimatedDurationMinutes = Integer.valueOf((plan.currentDistanceKm * 1.8).round());
        }

        plan.optimizedDistanceKm = computeTotalHaversineKm(plan.optimizedStops);
        plan.hasOptimizationImprovement = plan.optimizedStops.size() > 2 && plan.optimizedDistanceKm < plan.currentDistanceKm;
        return plan;
    }

    @AuraEnabled
    public static void applyOptimizedOrder(List<Id> orderedActivityIds) {
        ItineraryService.reorderActivities(orderedActivityIds);
    }

    private static Map<String, Decimal> fetchOsrmMetrics(List<RouteStopDTO> stops) {
        if (stops == null || stops.size() < 2) {
            return null;
        }
        try {
            List<String> coords = new List<String>();
            for (Integer i = 0; i < Math.min(stops.size(), 12); i++) {
                coords.add(String.valueOf(stops[i].longitude) + ',' + String.valueOf(stops[i].latitude));
            }
            HttpRequest req = new HttpRequest();
            req.setEndpoint('callout:OSRM_Routing_API/route/v1/driving/' + String.join(coords, ';') + '?overview=false');
            req.setMethod('GET');
            req.setTimeout(5000);

            HttpResponse res = new Http().send(req);
            if (res.getStatusCode() != 200 || String.isBlank(res.getBody())) {
                return null;
            }
            Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
            List<Object> routes = (List<Object>) body.get('routes');
            if (routes == null || routes.isEmpty()) {
                return null;
            }
            Map<String, Object> r0 = (Map<String, Object>) routes[0];
            Decimal distMeters = Decimal.valueOf(String.valueOf(r0.get('distance')));
            Decimal durSec = Decimal.valueOf(String.valueOf(r0.get('duration')));
            return new Map<String, Decimal>{
                'distanceKm' => (distMeters / 1000).setScale(1),
                'durationMin' => (durSec / 60).setScale(0)
            };
        } catch (Exception e) {
            return null;
        }
    }

    public static List<RouteStopDTO> nearestNeighborOrder(List<RouteStopDTO> stops) {
        if (stops == null || stops.size() <= 2) {
            return stops != null ? new List<RouteStopDTO>(stops) : new List<RouteStopDTO>();
        }
        List<RouteStopDTO> remaining = new List<RouteStopDTO>(stops);
        List<RouteStopDTO> ordered = new List<RouteStopDTO>();
        ordered.add(remaining.remove(0));

        while (!remaining.isEmpty()) {
            RouteStopDTO current = ordered[ordered.size() - 1];
            Integer bestIdx = 0;
            Decimal bestDist = 999999;
            for (Integer i = 0; i < remaining.size(); i++) {
                Decimal d = haversineKm(current.latitude, current.longitude, remaining[i].latitude, remaining[i].longitude);
                if (d < bestDist) {
                    bestDist = d;
                    bestIdx = i;
                }
            }
            ordered.add(remaining.remove(bestIdx));
        }
        return ordered;
    }

    public static Decimal computeTotalHaversineKm(List<RouteStopDTO> stops) {
        if (stops == null || stops.size() < 2) {
            return 0;
        }
        Decimal total = 0;
        for (Integer i = 0; i < stops.size() - 1; i++) {
            total += haversineKm(stops[i].latitude, stops[i].longitude, stops[i + 1].latitude, stops[i + 1].longitude);
        }
        return total.setScale(1);
    }

    public static Decimal haversineKm(Decimal lat1, Decimal lon1, Decimal lat2, Decimal lon2) {
        if (lat1 == null || lon1 == null || lat2 == null || lon2 == null) {
            return 0;
        }
        Double r = 6371.0;
        Double dLat = toRad(Double.valueOf(lat2 - lat1));
        Double dLon = toRad(Double.valueOf(lon2 - lon1));
        Double a = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
                   Math.cos(toRad(Double.valueOf(lat1))) * Math.cos(toRad(Double.valueOf(lat2))) *
                   Math.sin(dLon / 2) * Math.sin(dLon / 2);
        Double c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
        return Decimal.valueOf(r * c);
    }

    private static Double toRad(Double deg) {
        return deg * (Math.PI / 180.0);
    }
}
