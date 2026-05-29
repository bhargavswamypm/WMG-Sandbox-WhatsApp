import { LightningElement, api, track, wire } from 'lwc';
import getOpportunityDetails from '@salesforce/apex/OpportunityStageAlertController.getOpportunityDetails';
import getStagePicklistValues from '@salesforce/apex/OpportunityStageAlertController.getStagePicklistValues';
import getRepContacts from '@salesforce/apex/OpportunityStageAlertController.getRepContacts';
import getExistingAssignments from '@salesforce/apex/OpportunityStageAlertController.getExistingAssignments';
import createStageAlertRecordsWithContacts from '@salesforce/apex/OpportunityStageAlertController.createStageAlertRecordsWithContacts';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class OpportunityStageAlert extends LightningElement {
    @api recordId;
    @track opportunity;
    @track contactOptions = [];
    @track stageData = [];
    @track activeSections = []; // ✅ all collapsed by default
    isLoading = true;

    @wire(getOpportunityDetails, { oppId: '$recordId' })
    async wiredOpportunity({ data, error }) {
        if (data) {
            this.opportunity = data;
            await this.loadStagesAndAssignments();
        } else if (error) {
            console.error(error);
        }
    }

    @wire(getRepContacts)
    wiredContacts({ data, error }) {
        if (data) {
            this.contactOptions = data.map(c => ({
                label: c.Name,
                value: c.Id
            }));
        } else if (error) {
            console.error(error);
        }
    }

    async loadStagesAndAssignments() {
        try {
            this.isLoading = true;
            const [stages, existingAssignments] = await Promise.all([
                getStagePicklistValues({ opportunityId: this.recordId }),
                getExistingAssignments({ oppId: this.recordId })
            ]);

            const assignments = existingAssignments || {};
            this.stageData = (stages || []).map(stage => ({
                name: stage,
                selectedContacts: assignments[stage] ? [...assignments[stage]] : []
            }));
        } catch (err) {
            console.error('Error loading data:', err);
            this.showToast('Error', err.body?.message || err.message, 'error');
        } finally {
            this.isLoading = false;
        }
    }

    // ✅ Allow collapse all behavior
    handleAccordionToggle(event) {
        const openSections = event.detail.openSections;
        // If user clicks last open section → collapse all
        this.activeSections = Array.isArray(openSections) ? openSections : [openSections];
        if (this.activeSections.length === 1 && !this.activeSections[0]) {
            this.activeSections = []; // none open
        }
    }

    handleContactChange(event) {
        const stageName = event.target.dataset.stage;
        const selected = event.detail.value || [];
        this.stageData = this.stageData.map(item =>
            item.name === stageName
                ? { ...item, selectedContacts: selected }
                : item
        );
    }

    async handleSubmit() {
        this.isLoading = true;
        try {
            const stageContactsMap = {};
            this.stageData.forEach(item => {
                stageContactsMap[item.name] = item.selectedContacts;
            });

            await createStageAlertRecordsWithContacts({
                oppId: this.recordId,
                recordTypeName: this.opportunity.RecordType.Name,
                stageContactsMap
            });

            this.showToast('Success', 'Stage Alerts and Contact Personnel records created successfully.', 'success');
        } catch (err) {
            console.error(err);
            this.showToast('Error', err.body?.message || err.message, 'error');
        } finally {
            this.isLoading = false;
        }
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}