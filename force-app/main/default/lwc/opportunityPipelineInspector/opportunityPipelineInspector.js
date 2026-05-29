import { LightningElement, track } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import getCounts from '@salesforce/apex/OpportunityPipelineController.getCounts';
import getOpportunities from '@salesforce/apex/OpportunityPipelineController.getOpportunities';

export default class OpportunityPipelineInspector extends NavigationMixin(LightningElement) {
    // Date presets

    datePresetOptions = [
        { label: 'All', value: 'all' },
        { label: 'This Year', value: 'thisYear' },
        { label: 'This Month', value: 'thisMonth' },
        { label: 'This Week', value: 'thisWeek' },
        { label: 'Custom', value: 'custom' }
    ];
    @track datePreset = 'thisMonth';
    get showCustomDates() { return this.datePreset === 'custom'; }

    @track startDate = null;
    @track endDate = null;

    // Dual listbox (Filter By)
    @track displayDualBox = false;
    // temp selection while popover open
    @track selectedColumnsTemp = [];

    // available columns & selection (used to request fields)
    availableColumnOptions = [
        { label: 'Opportunity Name', value: 'Name' },
        { label: 'Account Name', value: 'Account.Name' },
        { label: 'Stage', value: 'StageName' },
        { label: 'Type', value: 'Type' },
        { label: 'Amount', value: 'Amount' },
        { label: 'Close Date', value: 'CloseDate' },
        { label: 'Investment Type', value: 'Investment_Type__c' },
        { label: 'SIP', value: 'SIP__c' },
        { label: 'Created Date', value: 'CreatedDate' },
        { label: 'RM', value: 'RM1__c'},
        { label: 'Opportunity Creator', value: 'Added_By__c'},
        { label: 'Assigned To', value:'Assigned_To__c'},
        { label: 'Follow-Up Comment', value:'Proposal_Comment__c'},
        { label: 'Investment Amount', value:'Investment_Amount__c'}

    ];
    @track selectedColumns = ['Name','Account.Name','StageName','Type','Amount','CloseDate'];

    // Tabs & data
    @track tabs = [
        { key: 'new', label: 'New Business', count: 0, class: 'tab' },
        { key: 'existing', label: 'Existing Business', count: 0, class: 'tab' },
        { key: 'newLumpsum', label: 'New Lumpsum', count: 0, class: 'tab' },
        { key: 'existingLumpsum', label: 'Existing Lumpsum', count: 0, class: 'tab' },
        { key: 'newSip', label: 'New SIP', count: 0, class: 'tab' },
        { key: 'existingSip', label: 'Existing SIP', count: 0, class: 'tab' }
    ];
    selectedTab = 'new';

    @track columns = [];
    @track records = [];
    get hasRecords() { return this.records && this.records.length > 0; }

    @track loading = false;
    @track errorMessage = null;

    sortedBy = '';
    sortedDirection = '';

    connectedCallback() {
        // set temp selection initially to current selection
        this.selectedColumnsTemp = [...this.selectedColumns];
        this.buildColumns();
        this.applyPreset(this.datePreset); // loads counts + records
    }

    /* ---------- Preset handling ---------- */
    handleDatePresetChange(event) {
        this.datePreset = event.detail.value;
        this.applyPreset(this.datePreset);
    }

    applyPreset(preset) {
        const today = new Date();
        let sd = null, ed = null;
        if (preset === 'all') { sd = null; ed = null; }
        else if (preset === 'thisYear') { sd = new Date(today.getFullYear(),0,1); ed = new Date(today.getFullYear(),11,31); }
        else if (preset === 'thisMonth') { sd = new Date(today.getFullYear(), today.getMonth(), 1); ed = new Date(today.getFullYear(), today.getMonth()+1, 0); }
        else if (preset === 'thisWeek') { const day = today.getDay(); const diff = (day===0)?-6:(1-day); const monday = new Date(today); monday.setDate(today.getDate()+diff); sd = new Date(monday.getFullYear(), monday.getMonth(), monday.getDate()); ed = new Date(sd); ed.setDate(sd.getDate()+6); }
        else if (preset === 'custom') { sd = this.startDate ? new Date(this.startDate) : null; ed = this.endDate ? new Date(this.endDate) : null; }

        this.startDate = sd ? this.toIsoDate(sd) : null;
        this.endDate = ed ? this.toIsoDate(ed) : null;

        this.loadCounts();
        this.loadRecordsForTab(this.selectedTab);
    }

    toIsoDate(d) {
        const yyyy = d.getFullYear();
        const mm = String(d.getMonth()+1).padStart(2,'0');
        const dd = String(d.getDate()).padStart(2,'0');
        return `${yyyy}-${mm}-${dd}`;
    }

    handleStartDateChange(e) {
        this.startDate = e.target.value;
        this.datePreset = 'custom';
        this.loadCounts();
        this.loadRecordsForTab(this.selectedTab);
    }
    handleEndDateChange(e) {
        this.endDate = e.target.value;
        this.datePreset = 'custom';
        this.loadCounts();
        this.loadRecordsForTab(this.selectedTab);
    }

    /* ---------- Filter By (dual listbox) ---------- */
    handleDualBoxChange() {
        this.displayDualBox = !this.displayDualBox;
        // init temp selection
        this.selectedColumnsTemp = [...this.selectedColumns];
    }
    handleColumnsTempChange(event) {
        this.selectedColumnsTemp = event.detail.value;
    }
    applyDualSelection() {
        // apply temp selection to real selection, rebuild columns, reload records
        this.selectedColumns = this.selectedColumnsTemp && this.selectedColumnsTemp.length ? [...this.selectedColumnsTemp] : ['Name'];
        this.buildColumns();
        this.loadRecordsForTab(this.selectedTab);
        this.displayDualBox = false;
    }
    cancelDualSelection() {
        this.displayDualBox = false;
        this.selectedColumnsTemp = [...this.selectedColumns];
    }

    /* ---------- Tabs & columns ---------- */
    buildColumns() {
        const mapping = {
           'Name': {
            label: 'Opportunity Name',
            fieldName: 'opportunityUrl',     
            type: 'url',
            sortable: true,
            typeAttributes: {
                label: { fieldName: 'linkLabel' }, 
                target: '_blank'
            }},
'Account.Name': {
    label: 'Account Name',
    fieldName: 'accountUrl',
    type: 'url',
    sortable: false,
    typeAttributes: {
        label: { fieldName: 'accountName' },
        target: '_blank'
    }
},
            'StageName': { label: 'Stage', fieldName: 'StageName', type: 'text', sortable: true },
            'Type': { label: 'Type', fieldName: 'Type', type: 'text', sortable: true },
            'Amount': { label: 'Amount', fieldName: 'Amount', type: 'currency', sortable: true },
            'CloseDate': { label: 'Close Date', fieldName: 'CloseDate', type: 'date', sortable: true },
            'Investment_Type__c': { label: 'Investment Type', fieldName: 'Investment_Type__c', type: 'text', sortable: true },
            'SIP__c': { label: 'SIP', fieldName: 'SIP__c', type: 'currency', sortable: true },
            'CreatedDate': { label: 'Created Date', fieldName: 'CreatedDate', type: 'date', sortable: true },
            'RM1__c': { label: 'RM', fieldName: 'RM1__c', type: 'text', sortable: true },
            'Added_By__c': { label: 'Opportunity Creator', fieldName: 'Added_By__c', type: 'text', sortable: true },
            'Assigned_To__c': { label: 'Assigned To', fieldName: 'Assigned_To__c', type: 'text', sortable: true },
            'Proposal_Comment__c': { label: 'Follow-Up Comment', fieldName: 'Proposal_Comment__c', type: 'text', sortable: true },
            'Investment_Amount__c': { label: 'Investment Amount', fieldName: 'Investment_Amount__c', type: 'currency', sortable: true }

        };
        const cols = [];
        this.selectedColumns.forEach(col => { if (mapping[col]) cols.push(mapping[col]); });
        this.columns = cols;
    }

    handleTabClick(event) {
        const key = event.currentTarget.dataset.key;
        if (!key) return;
        this.selectedTab = key;
        this.tabs = this.tabs.map(t => ({ ...t, class: t.key === key ? 'tab active' : 'tab' }));
        this.loadRecordsForTab(key);
    }

    handleSort(event) {
        this.sortedBy = event.detail.fieldName;
        this.sortedDirection = event.detail.sortDirection;
        const data = JSON.parse(JSON.stringify(this.records));
        data.sort((a,b) => {
            const va = a[this.sortedBy], vb = b[this.sortedBy];
            if (va === vb) return 0;
            if (va == null) return 1;
            if (vb == null) return -1;
            return this.sortedDirection === 'asc' ? (va > vb ? 1 : -1) : (va > vb ? -1 : 1);
        });
        this.records = data;
    }

    /* ---------- Server calls ---------- */
    loadCounts() {
        this.errorMessage = null;
        getCounts({ startDate: this.startDate, endDate: this.endDate })
            .then(result => {
                console.log('PIPELINE FROM APEX =>', JSON.stringify(result));

               // this.tabs = this.tabs.map(t => ({ ...t, count: result && result[t.key] ? result[t.key] : 0 }));
               this.tabs = this.tabs.map(t => {
    const metric = result ? result[t.key] : null;

    return {
        ...t,
        count: metric ? metric.count : 0,
        amount: metric ? metric.amount : 0
    };
});

            })
            .catch(err => {
                this.errorMessage = this.extractError(err) || 'Error fetching counts';
                this.tabs = this.tabs.map(t => ({ ...t, count: 0 }));
            });
    }

    loadRecordsForTab(tabKey) {
        this.loading = true;
        this.errorMessage = null;
        const fieldsToRequest = this.selectedColumns.slice();
        if (!fieldsToRequest.includes('Id')) fieldsToRequest.unshift('Id');

        getOpportunities({
            tabKey: tabKey,
            startDate: this.startDate,
            endDate: this.endDate,
            fieldList: fieldsToRequest,
            limitSize: 200,
            offsetSize: 0
        })
        .then(result => {
            const rows = result.map(r => {
                const obj = { Id: r.Id };
                fieldsToRequest.forEach(f => {
                    if (f === 'Id') return;
                    if (f === 'Account.Name') {
    if (r.Account) {
        obj.accountName = r.Account.Name || null;
        obj.accountUrl = `/lightning/r/Account/${r.Account.Id}/view`;
    } else {
        obj.accountName = null;
        obj.accountUrl = null;
    }
}

                    else obj[f] = r[f];
                });

console.log('data coming', JSON.stringify(result));

                obj.opportunityUrl = `/lightning/r/Opportunity/${r.Id}/view`;
        obj.linkLabel = r.Name || this.getNestedValue(r, 'Name') || '';
                return obj;
            });
            this.records = rows;
        })
        .catch(err => {
            this.records = [];
            this.errorMessage = this.extractError(err) || 'Error fetching opportunities';
            console.error('Apex error: ', err);
        })
        .finally(() => this.loading = false);
    }

    extractError(err) {
        if (!err) return null;
        if (err.body && err.body.message) return err.body.message;
        if (Array.isArray(err.body)) return err.body.map(e => e.message).join('; ');
        return (err.message) ? err.message : JSON.stringify(err);
    }
    
    openListView() {
    // Opens the standard Opportunity object list view (Recent)
    this[NavigationMixin.Navigate]({
        type: 'standard__objectPage',
        attributes: {
            objectApiName: 'Opportunity',
            actionName: 'list'
        },
        state: {
            filterName: 'Recent' // change to a List View Id like '00B...' to open a specific list view
        }
    });
}


}