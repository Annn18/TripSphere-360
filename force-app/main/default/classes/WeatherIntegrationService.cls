/**
 * @description Weather-Aware Travel Assistant service using Named Credential callouts.
 *              Falls back to clearly labelled demo weather data if external API access
 *              or coordinates are unavailable.
 */
public with sharing class WeatherIntegrationService {
    public class DailyForecastDTO {
        @AuraEnabled public String forecastDate;
        @AuraEnabled public Decimal maxTempC;
        @AuraEnabled public Decimal minTempC;
        @AuraEnabled public Integer precipitationChance;
        @AuraEnabled public String condition;
    }

    public class WeatherReportDTO {
        @AuraEnabled public String destinationName;
        @AuraEnabled public Boolean isDemoData;
        @AuraEnabled public String dataSourceLabel;
        @AuraEnabled public String summaryAlert;
        @AuraEnabled public String severity;
        @AuraEnabled public List<DailyForecastDTO> dailyForecast;
        @AuraEnabled public List<String> alternativeSuggestions;
    }

    @AuraEnabled
    public static WeatherReportDTO getTripWeather(Id tripId, Boolean saveAlertOnRisk) {
        if (tripId == null) {
            throw new AuraHandledException('Trip ID is required.');
        }

        List<Trip__c> trips = [
            SELECT Id, Name, Destination__c, Destination__r.Name, Destination__r.City__c,
                   Destination__r.Latitude__c, Destination__r.Longitude__c,
                   Destination__r.Ideal_Weather__c, Destination__r.Category__c
            FROM Trip__c
            WHERE Id = :tripId
            WITH USER_MODE
            LIMIT 1
        ];
        if (trips.isEmpty()) {
            throw new AuraHandledException('Trip not found or inaccessible.');
        }
        Trip__c trip = trips[0];
        String destName = trip.Destination__r != null ? trip.Destination__r.Name : trip.Name;

        WeatherReportDTO report;
        if (trip.Destination__r != null && trip.Destination__r.Latitude__c != null && trip.Destination__r.Longitude__c != null) {
            report = fetchLiveWeather(destName, trip.Destination__r.Latitude__c, trip.Destination__r.Longitude__c);
        }
        if (report == null) {
            report = buildDemoWeather(
                destName,
                trip.Destination__r != null ? trip.Destination__r.Ideal_Weather__c : 'Mild',
                trip.Destination__r != null ? trip.Destination__r.Category__c : 'Adventure'
            );
        }

        if (saveAlertOnRisk == true && String.isNotBlank(report.summaryAlert) && Schema.sObjectType.Travel_Alert__c.isCreateable()) {
            Travel_Alert__c alert = new Travel_Alert__c(
                Trip__c = trip.Id,
                Destination__c = trip.Destination__c,
                Alert_Type__c = 'Weather',
                Severity__c = String.isNotBlank(report.severity) ? report.severity : 'Info',
                Title__c = 'Weather Advisory: ' + destName,
                Message__c = report.summaryAlert + ' (' + report.dataSourceLabel + ')',
                Is_Demo_Data__c = report.isDemoData,
                Alert_Date__c = Datetime.now()
            );
            SObjectAccessDecision dec = Security.stripInaccessible(
                AccessType.CREATABLE,
                new List<Travel_Alert__c>{ alert }
            );
            insert as user dec.getRecords();
        }

        return report;
    }

    private static WeatherReportDTO fetchLiveWeather(String destName, Decimal lat, Decimal lon) {
        try {
            HttpRequest req = new HttpRequest();
            String path =
                'callout:Open_Meteo_Weather_API/v1/forecast?latitude=' + String.valueOf(lat) +
                '&longitude=' + String.valueOf(lon) +
                '&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max,weathercode&timezone=auto&forecast_days=5';
            req.setEndpoint(path);
            req.setMethod('GET');
            req.setTimeout(6000);

            Http http = new Http();
            HttpResponse res = http.send(req);
            if (res.getStatusCode() != 200 || String.isBlank(res.getBody())) {
                return null;
            }

            Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
            Map<String, Object> daily = (Map<String, Object>) parsed.get('daily');
            if (daily == null) {
                return null;
            }

            List<Object> dates = (List<Object>) daily.get('time');
            List<Object> maxTemps = (List<Object>) daily.get('temperature_2m_max');
            List<Object> minTemps = (List<Object>) daily.get('temperature_2m_min');
            List<Object> precip = (List<Object>) daily.get('precipitation_probability_max');
            List<Object> codes = (List<Object>) daily.get('weathercode');

            WeatherReportDTO dto = new WeatherReportDTO();
            dto.destinationName = destName;
            dto.isDemoData = false;
            dto.dataSourceLabel = 'Live Forecast via Open-Meteo Named Credential';
            dto.dailyForecast = new List<DailyForecastDTO>();

            Integer maxPrecip = 0;
            Decimal lowestTemp = 99;
            for (Integer i = 0; i < dates.size(); i++) {
                DailyForecastDTO d = new DailyForecastDTO();
                d.forecastDate = String.valueOf(dates[i]);
                d.maxTempC = maxTemps != null && i < maxTemps.size() && maxTemps[i] != null ? Decimal.valueOf(String.valueOf(maxTemps[i])) : 25;
                d.minTempC = minTemps != null && i < minTemps.size() && minTemps[i] != null ? Decimal.valueOf(String.valueOf(minTemps[i])) : 16;
                d.precipitationChance = precip != null && i < precip.size() && precip[i] != null ? Integer.valueOf(String.valueOf(precip[i])) : 10;
                Integer wcode = codes != null && i < codes.size() && codes[i] != null ? Integer.valueOf(String.valueOf(codes[i])) : 0;
                d.condition = mapWeatherCode(wcode);
                dto.dailyForecast.add(d);

                if (d.precipitationChance > maxPrecip) maxPrecip = d.precipitationChance;
                if (d.minTempC < lowestTemp) lowestTemp = d.minTempC;
            }

            populateSuggestionsAndAdvisory(dto, maxPrecip, lowestTemp);
            return dto;
        } catch (Exception e) {
            return null;
        }
    }

    public static WeatherReportDTO buildDemoWeather(String destName, String idealWeather, String category) {
        WeatherReportDTO dto = new WeatherReportDTO();
        dto.destinationName = destName;
        dto.isDemoData = true;
        dto.dataSourceLabel = 'DEMO DATA (External Weather API unavailable)';
        dto.dailyForecast = new List<DailyForecastDTO>();

        Date baseDate = Date.today();
        List<Integer> precipPattern = new List<Integer>{ 15, 25, 65, 30, 10 };
        for (Integer i = 0; i < 5; i++) {
            DailyForecastDTO d = new DailyForecastDTO();
            d.forecastDate = String.valueOf(baseDate.addDays(i));
            d.maxTempC = idealWeather == 'Cool & Crisp' || idealWeather == 'Snowy' ? 14 + i : 29 + Math.mod(i, 3);
            d.minTempC = idealWeather == 'Cool & Crisp' || idealWeather == 'Snowy' ? 4 + i : 20 + Math.mod(i, 2);
            d.precipitationChance = precipPattern[i];
            d.condition = precipPattern[i] >= 60 ? 'Showers Expected' : (idealWeather == 'Cool & Crisp' ? 'Crisp & Partly Cloudy' : 'Clear & Sunny');
            dto.dailyForecast.add(d);
        }

        populateSuggestionsAndAdvisory(dto, 65, dto.dailyForecast[0].minTempC);
        if (category == 'Beaches') {
            dto.alternativeSuggestions.add('Swap mid-day water sports on Day 3 for coastal museum or spa indoor time.');
        }
        return dto;
    }

    private static void populateSuggestionsAndAdvisory(WeatherReportDTO dto, Integer maxPrecip, Decimal lowestTemp) {
        dto.alternativeSuggestions = new List<String>();
        if (maxPrecip >= 60) {
            dto.severity = 'Warning';
            dto.summaryAlert = 'High rain probability (' + maxPrecip + '%) detected during forecast window.';
            dto.alternativeSuggestions.add('Move outdoor treks or sightseeing to lower-rain mornings.');
            dto.alternativeSuggestions.add('Keep indoor cultural museums, cafes, or wellness activities as backup.');
        } else if (lowestTemp <= 5) {
            dto.severity = 'Warning';
            dto.summaryAlert = 'Cold temperatures expected (down to ' + lowestTemp + ' C). Pack thermal layers.';
            dto.alternativeSuggestions.add('Schedule outdoor viewpoints around midday warmth (11:00–15:00).');
        } else {
            dto.severity = 'Info';
            dto.summaryAlert = 'Favorable travel weather conditions expected across the 5-day window.';
            dto.alternativeSuggestions.add('Great window for sunrise viewpoints, walking tours, and outdoor excursions.');
        }
    }

    private static String mapWeatherCode(Integer code) {
        if (code == 0) return 'Clear Sky';
        if (code <= 3) return 'Partly Cloudy';
        if (code <= 48) return 'Fog / Mist';
        if (code <= 67) return 'Rain / Drizzle';
        if (code <= 77) return 'Snowfall';
        if (code <= 82) return 'Rain Showers';
        return 'Thunderstorm';
    }
}
