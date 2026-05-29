import { LightningElement, api, wire } from 'lwc';
import getAllCounts from '@salesforce/apex/WealthOpportunityController.getAllCounts';

export default class OpportunityTabsParent extends LightningElement {
    @api recordId;

    counts = {};

    @wire(getAllCounts, { accountId: '$recordId' })
    wiredCounts({ data }) {
        if (data) {
            this.counts = data;
        }
    }

    get wealthTabLabel() {
        return `Wealth (${this.counts.Wealth || 0})`;
    }
    get brokingTabLabel() {
        return `Broking (${this.counts.Broking || 0})`;
    }
    get insuranceTabLabel() {
        return `Insurance (${this.counts.Insurance || 0})`;
    }
    get eliteTabLabel() {
        return `Elite (${this.counts.Elite || 0})`;
    }
    get foundationTabLabel() {
        return `Foundation (${this.counts.Foundation || 0})`;
    }
}