import { LightningElement, api } from 'lwc';

export default class DestinationCard extends LightningElement {
    @api destination;
    imageFailed = false;

    get showImage() {
        return Boolean(this.destination?.Image_URL__c) && !this.imageFailed;
    }

    get fallbackStyle() {
        const cat = this.destination?.Category__c || '';
        const palettes = {
            Mountains: 'linear-gradient(135deg, #0f2942 0%, #1e40af 50%, #0d9488 100%)',
            Beaches: 'linear-gradient(135deg, #0369a1 0%, #0ea5e9 55%, #14b8a6 100%)',
            Adventure: 'linear-gradient(135deg, #134e4a 0%, #0f766e 50%, #f59e0b 100%)',
            'Historical Places': 'linear-gradient(135deg, #451a03 0%, #92400e 55%, #d97706 100%)',
            Wildlife: 'linear-gradient(135deg, #14532d 0%, #15803d 60%, #65a30d 100%)',
            'Religious Tourism': 'linear-gradient(135deg, #4c1d95 0%, #7c3aed 55%, #f59e0b 100%)',
            Relaxation: 'linear-gradient(135deg, #0f2942 0%, #0d9488 60%, #5eead4 100%)',
            'Budget Travel': 'linear-gradient(135deg, #1e293b 0%, #0284c7 60%, #10b981 100%)',
        };
        return `background: ${palettes[cat] || 'linear-gradient(135deg, #0f2942 0%, #0ea5e9 100%)'};`;
    }

    get locationLabel() {
        const parts = [this.destination?.City__c, this.destination?.Country__c, this.destination?.Region__c].filter(Boolean);
        return parts.join(' • ');
    }

    get bestSeasonLabel() {
        return this.destination?.Best_Season__c || 'Year-Round';
    }

    get weatherLabel() {
        return this.destination?.Ideal_Weather__c || 'Mild';
    }

    get dailyCost() {
        return this.destination?.Estimated_Daily_Cost__c ?? this.destination?.Estimated_Cost__c ?? 0;
    }

    get shortDescription() {
        const text = this.destination?.Description__c || 'Curated TripSphere 360 destination ready for custom itinerary planning.';
        return text.length > 130 ? `${text.slice(0, 127)}...` : text;
    }

    get activityPreview() {
        const raw = this.destination?.Recommended_Activities__c;
        if (!raw) {
            return [];
        }
        return raw
            .split(/[\n,;]+/)
            .map((item) => item.trim())
            .filter(Boolean)
            .slice(0, 3);
    }

    handleImageError() {
        this.imageFailed = true;
    }

    handleViewDetails() {
        this.dispatchEvent(
            new CustomEvent('viewdetails', {
                detail: { destinationId: this.destination.Id, destination: this.destination },
            })
        );
    }

    handlePlanTrip() {
        this.dispatchEvent(
            new CustomEvent('plantrip', {
                detail: { destinationId: this.destination.Id, destination: this.destination },
            })
        );
    }
}
