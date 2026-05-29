import { LightningElement, track } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import getCounts from '@salesforce/apex/OpportunityTabsController.getCounts';
import getOpportunities from '@salesforce/apex/OpportunityTabsController.getOpportunities';

export default class OpportunityTabs extends NavigationMixin(LightningElement) {
    datePresetOptions = [
        { label: 'All', value: 'all' },
        { label: 'This Year', value: 'thisYear' },
        { label: 'This Month', value: 'thisMonth' },
        { label: 'This Week', value: 'thisWeek' },
        { label: 'Custom', value: 'custom' }
    ];
    @track datePreset = 'all';
    get showCustomDates() { return this.datePreset === 'custom'; }

    @track startDate = null;
    @track endDate = null;

    // dual listbox
    @track displayDualBox = false;
    @track selectedColumnsTemp = [];
    availableColumnOptions = [
        { label: 'Opportunity Name', value: 'Name' },
        { label: 'Account Name', value: 'Account.Name' },
        { label: 'Stage', value: 'StageName' },
        { label: 'Type', value: 'Type' },
        { label: 'Amount', value: 'Amount' },
        { label: 'Close Date', value: 'CloseDate' },
        { label: 'Investment Type', value: 'Investment_Type__c' },
        { label: 'SIP', value: 'SIP__c' },
        { label: 'Record Type', value: 'RecordType.DeveloperName' },
        { label: 'Created Date', value: 'CreatedDate' }
    ];
    @track selectedColumns = ['Name','Account.Name','StageName','Type','Amount','CloseDate'];

    // stage popover state (Sort By)
    @track showSortPopover = false;
    @track stageOptions = [
        { label: 'Draft', value: 'Draft' },
        { label: 'DMAT Account Creation', value: 'DMAT Account Creation' },
        { label: 'Proposal', value: 'Proposal' },
        { label: 'Discussion', value: 'Discussion' },
        { label: 'Documentation', value: 'Documentation' },
        { label: 'KYC & Account Creation', value: 'KYC & Account Creation' },
        { label: 'Policy Recommendation', value: 'Policy Recommendation' },
        { label: 'Quatation', value: 'Quatation' },
        { label: 'Transaction Processed', value: 'Transaction Processed' },
        { label: 'Closed Won', value: 'Closed Won' },
        { label: 'On Hold', value: 'On Hold' }
    ];
    @track selectedStage = null;      // applied stage filter
    @track selectedStageTemp = null;  // temp selection in popover

    // tabs
    @track tabs = [
        { key: 'wealth', label: 'Wealth', count: 0, class: 'tab' },
        { key: 'broking', label: 'Broking', count: 0, class: 'tab' },
        { key: 'insurance', label: 'Insurance', count: 0, class: 'tab' },
        { key: 'foundation', label: 'Foundation', count: 0, class: 'tab' },
        { key: 'elite', label: 'Elite', count: 0, class: 'tab' }
    ];
    selectedTab = 'wealth';

    // datatable & pagination
    @track columns = [];
    @track records = [];
    get hasRecords() { return this.records && this.records.length > 0; }

    @track pageSizeOptions = [
        { label: '25', value: '25' },
        { label: '50', value: '50' },
        { label: '100', value: '100' },
        { label: '500', value: '500' }
    ];
    @track pageSize = '50';
    currentPage = 1;
    totalRecords = 0;

    get startRecordIndex() { return ((this.currentPage - 1) * parseInt(this.pageSize,10)) + 1; }
    get endRecordIndex() { const end = this.currentPage * parseInt(this.pageSize,10); return end > this.totalRecords ? this.totalRecords : end; }
    get isPrevDisabled() { return this.currentPage <= 1; }
    get isNextDisabled() { return (this.currentPage * parseInt(this.pageSize,10)) >= this.totalRecords; }

    @track loading = false;
    @track errorMessage = null;

    sortedBy = '';
    sortedDirection = '';

    connectedCallback() {
        this.selectedColumnsTemp = [...this.selectedColumns];
        this.buildColumns();
        this.loadCounts();
        this.loadRecordsForTab(this.selectedTab);
    }

    /* ---------- Date preset ---------- */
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

        this.currentPage = 1;
        this.loadCounts();
        this.loadRecordsForTab(this.selectedTab);
    }

    toIsoDate(d) {
        const yyyy = d.getFullYear();
        const mm = (d.getMonth() + 1).toString().padStart(2,'0');
        const dd = d.getDate().toString().padStart(2,'0');
        return `${yyyy}-${mm}-${dd}`;
    }

    handleStartDateChange(e) { this.startDate = e.target.value; this.datePreset = 'custom'; this.currentPage = 1; this.loadCounts(); this.loadRecordsForTab(this.selectedTab); }
    handleEndDateChange(e) { this.endDate = e.target.value; this.datePreset = 'custom'; this.currentPage = 1; this.loadCounts(); this.loadRecordsForTab(this.selectedTab); }

    /* ---------- Dual listbox ---------- */
    handleDualBoxChange() { this.displayDualBox = !this.displayDualBox; this.selectedColumnsTemp = [...this.selectedColumns]; }
    handleColumnsTempChange(event) { this.selectedColumnsTemp = event.detail.value; }
    applyDualSelection() { this.selectedColumns = this.selectedColumnsTemp && this.selectedColumnsTemp.length ? [...this.selectedColumnsTemp] : ['Name']; this.buildColumns(); this.currentPage = 1; this.loadRecordsForTab(this.selectedTab); this.displayDualBox = false; }
    cancelDualSelection() { this.displayDualBox = false; this.selectedColumnsTemp = [...this.selectedColumns]; }

    /* ---------- Sort By (stage) popover handlers ---------- */
    toggleSortPopover() {
        this.showSortPopover = !this.showSortPopover;
        // init temp
        this.selectedStageTemp = this.selectedStage;
    }
    handleStageTempChange(event) {
        this.selectedStageTemp = event.detail.value;
    }
    applyStageFilter() {
        // set applied stage, close popover and reload
        this.selectedStage = this.selectedStageTemp;
        this.showSortPopover = false;
        this.currentPage = 1;
        this.loadCounts();
        this.loadRecordsForTab(this.selectedTab);
    }
    clearStageFilter() {
        this.selectedStage = null;
        this.selectedStageTemp = null;
        this.showSortPopover = false;
        this.currentPage = 1;
        this.loadCounts();
        this.loadRecordsForTab(this.selectedTab);
    }

    /* ---------- Columns & tabs ---------- */
    buildColumns() {
        const mapping = {
            'Name': { label: 'Opportunity Name', fieldName: 'opportunityUrl', type: 'url', sortable: true, typeAttributes: { label: { fieldName: 'linkLabel' }, target: '_blank' } },
            'Account.Name': { label: 'Account Name', fieldName: 'Account_Name', type: 'text', sortable: true },
            'StageName': { label: 'Stage', fieldName: 'StageName', type: 'text', sortable: true },
            'Type': { label: 'Type', fieldName: 'Type', type: 'text', sortable: true },
            'Amount': { label: 'Amount', fieldName: 'Amount', type: 'currency', sortable: true },
            'CloseDate': { label: 'Close Date', fieldName: 'CloseDate', type: 'date', sortable: true },
            'Investment_Type__c': { label: 'Investment Type', fieldName: 'Investment_Type__c', type: 'text', sortable: true },
            'SIP__c': { label: 'SIP', fieldName: 'SIP__c', type: 'currency', sortable: true },
            'RecordType.DeveloperName': { label: 'Record Type', fieldName: 'RecordType_DevName', type: 'text', sortable: true },
            'CreatedDate': { label: 'Created Date', fieldName: 'CreatedDate', type: 'date', sortable: true }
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
        this.currentPage = 1;
        this.loadRecordsForTab(key);
    }

    handleSort(event) {
        this.sortedBy = event.detail.fieldName;
        this.sortedDirection = event.detail.sortDirection;
        const data = JSON.parse(JSON.stringify(this.records));
        const field = this.sortedBy;
        data.sort((a,b) => {
            const va = a[field], vb = b[field];
            if (va === vb) return 0;
            if (va == null) return 1;
            if (vb == null) return -1;
            return this.sortedDirection === 'asc' ? (va > vb ? 1 : -1) : (va > vb ? -1 : 1);
        });
        this.records = data;
    }

    /* ---------- Pagination ---------- */
    handlePageSizeChange(event) { this.pageSize = event.detail.value; this.currentPage = 1; this.loadRecordsForTab(this.selectedTab); }
    prevPage() { if (this.currentPage > 1) { this.currentPage--; this.loadRecordsForTab(this.selectedTab); } }
    nextPage() { if ((this.currentPage * parseInt(this.pageSize,10)) < this.totalRecords) { this.currentPage++; this.loadRecordsForTab(this.selectedTab); } }

    /* ---------- Server calls (pass stage filter) ---------- */
    loadCounts() {
        this.errorMessage = null;
        getCounts({ startDate: this.startDate, endDate: this.endDate, stageName: this.selectedStage })
            .then(result => {
                this.tabs = this.tabs.map(t => ({ ...t, count: result && result[t.key] ? result[t.key] : 0 }));
                this.totalRecords = this.tabs.find(x => x.key === this.selectedTab)?.count || 0;
            })
            .catch(err => {
                this.errorMessage = this.extractError(err) || 'Error fetching counts';
                this.tabs = this.tabs.map(t => ({ ...t, count: 0 }));
                this.totalRecords = 0;
            });
    }

    loadRecordsForTab(tabKey) {
        this.loading = true;
        this.errorMessage = null;

        const fieldsToRequest = this.selectedColumns.slice();
        if (!fieldsToRequest.includes('Id')) fieldsToRequest.unshift('Id');

        const limitSize = parseInt(this.pageSize,10);
        const offsetSize = (this.currentPage - 1) * limitSize;

        getOpportunities({
            tabKey: tabKey,
            startDate: this.startDate,
            endDate: this.endDate,
            fieldList: fieldsToRequest,
            limitSize: limitSize,
            offsetSize: offsetSize,
            stageName: this.selectedStage
        })
        .then(result => {
            this.totalRecords = this.tabs.find(x => x.key === tabKey)?.count || this.totalRecords;
            const rows = result.map(r => {
                const obj = { Id: r.Id };
                obj.opportunityUrl = `/lightning/r/Opportunity/${r.Id}/view`;
                obj.linkLabel = r.Name || '';
                fieldsToRequest.forEach(f => {
                    if (f === 'Id') return;
                    if (f === 'Account.Name') obj['Account_Name'] = r.Account ? (r.Account.Name || null) : null;
                    else if (f === 'RecordType.DeveloperName') obj['RecordType_DevName'] = r.RecordType ? r.RecordType.DeveloperName : null;
                    else obj[f] = r[f];
                });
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
        this[NavigationMixin.Navigate]({
            type: 'standard__objectPage',
            attributes: { objectApiName: 'Opportunity', actionName: 'list' },
            state: { filterName: 'Recent' }
        });
    }
}