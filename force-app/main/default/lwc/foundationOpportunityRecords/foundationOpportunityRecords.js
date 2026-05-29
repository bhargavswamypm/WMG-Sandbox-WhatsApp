import { LightningElement, api, track, wire } from 'lwc';
import getWealthOpportunities from '@salesforce/apex/WealthOpportunityController.getWealthOpportunities';

export default class FoundationOpportunityRecords extends LightningElement {
    @api recordId;
    @track records = [];
    @track error;
    dataLoaded = false; // track whether wire has returned

    columns = [
        {
            label: 'Opportunity Name',
            fieldName: 'opportunityUrl',
            type: 'url',
            typeAttributes: {
                label: { fieldName: 'linkLabel' },
                target: '_self' // <-- open in same tab
            }
        },
        { label: 'Stage', fieldName: 'StageName', type: 'text' },
      { label: 'Probability', fieldName: 'ProbabilityDisplay', type: 'percent', cellAttributes: { alignment: 'left' } },

        { label: 'Close Date', fieldName: 'CloseDate', type: 'date' }
    ];

    get hasRecords() {
        // true only when wire ran and there is at least one record
        return this.dataLoaded && this.records && this.records.length > 0;
    }

    @wire(getWealthOpportunities, { accountId: '$recordId' , typeName: 'WMG_Foundation' })
    wiredOpportunities({ error, data }) {
        this.dataLoaded = true;

        if (data) {
            this.records = data.map(opp => {
                const name = opp.Name || '(No Name)';
                
                return {
                    ...opp,
                    ProbabilityDisplay: opp.Probability != null ? opp.Probability / 100 : null,

                    opportunityUrl: `/lightning/r/Opportunity/${opp.Id}/view`,
                    linkLabel: name
                };
            });
            this.error = undefined;
        } else if (error) {
            // show a meaningful message
            this.records = [];
            this.error = (error.body && error.body.message) ? error.body.message : JSON.stringify(error);
        } else {
            // no data, no error
            this.records = [];
            this.error = undefined;
        }
    }
}