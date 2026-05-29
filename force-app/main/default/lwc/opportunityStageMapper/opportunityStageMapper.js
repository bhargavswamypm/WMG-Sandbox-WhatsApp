import { LightningElement, api, track } from 'lwc';
import getOpportunityStageNames from '@salesforce/apex/OpportunityStageMappingController.getOpportunityStageNames';
import getMappings from '@salesforce/apex/OpportunityStageMappingController.getMappings';
import saveMappings from '@salesforce/apex/OpportunityStageMappingController.saveMappings';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class OpportunityStageMapper extends LightningElement {
    @api recordId; // opportunity record id when placed on record page
    @track rows = []; // [{stageName, contacts: [{id,name}]}]
    @track loading = true;
    @track error;

    connectedCallback() {
        this.loadData();
    }

    async loadData() {
        this.loading = true;
        this.error = undefined;
        try {
            // get all stage picklist values
            const stages = await getOpportunityStageNames();
            // initialize rows map with empty contacts
            const rowsMap = {};
            for (let s of stages) {
                rowsMap[s] = { stageName: s, contacts: [] };
            }
            // get existing mappings for this opportunity
            if (this.recordId) {
                const existing = await getMappings({ opportunityId: this.recordId });
                if (existing && existing.length) {
                    for (let r of existing) {
                        if (rowsMap[r.stageName]) {
                            rowsMap[r.stageName].contacts = r.contacts ? r.contacts.map(c => ({ id: c.id, name: c.name })) : [];
                        } else {
                            // in case mapping stage is not in current picklist (edge-case)
                            rowsMap[r.stageName] = { stageName: r.stageName, contacts: r.contacts ? r.contacts.map(c => ({ id: c.id, name: c.name })) : [] };
                        }
                    }
                }
            }
            // convert map to array in picklist order
            this.rows = stages.map(s => rowsMap[s]);
            this.loading = false;
        } catch (err) {
            this.loading = false;
            this.error = (err.body && err.body.message) ? err.body.message : String(err);
        }
    }

handleAssignedToSelected(event) {
    const contactId = event.detail.contactId;
    const contactName = event.detail.contactName;

    // Find the currently focused row (if using data attributes, else handle globally)
    const rowIndex = parseInt(event.target.closest('.slds-box').dataset.index, 10);

    if (!isNaN(rowIndex)) {
        const row = this.rows[rowIndex];
        if (!row.contacts.find(c => c.id === contactId)) {
            row.contacts.push({ id: contactId, name: contactName });
            this.rows = [...this.rows];
        }
    }
}



    handleRemovePill(event) {
        const rowIndex = parseInt(event.target.dataset.rowindex, 10);
        const contactId = event.target.dataset.contactid;
        if (rowIndex === undefined || contactId === undefined) return;
        const row = this.rows[rowIndex];
        if (!row || !row.contacts) return;
        row.contacts = row.contacts.filter(c => c.id !== contactId);
        this.rows = [...this.rows];
    }

    handleAddEmpty(event) {
        const rowIndex = parseInt(event.target.dataset.rowindex, 10);
        // not strictly necessary: user clicks Add Another, we might focus the lookup - but keep no-op
        // We leave the lookup available for additional selection (lookup is always visible)
    }

    async handleSave() {
        if (!this.recordId) {
            this.dispatchEvent(new ShowToastEvent({ title: 'Error', message: 'No Opportunity Id found.', variant: 'error' }));
            return;
        }
        this.loading = true;
        const inputs = [];
      for (let r of this.rows) {
    const contactIds = r.contacts && r.contacts.length ? r.contacts.map(c => c.id) : [];
    inputs.push({ stageName: r.stageName, contactIds: contactIds });
}

        try {
            await saveMappings({ opportunityId: this.recordId, inputs: inputs });
            this.loading = false;
            this.dispatchEvent(new ShowToastEvent({ title: 'Success', message: 'Stage mappings saved', variant: 'success' }));
            // reload to reflect database state and remove duplicates
            this.loadData();
        } catch (err) {
            this.loading = false;
            const msg = (err.body && err.body.message) ? err.body.message : String(err);
            this.dispatchEvent(new ShowToastEvent({ title: 'Error saving mappings', message: msg, variant: 'error' }));
        }
    }
}