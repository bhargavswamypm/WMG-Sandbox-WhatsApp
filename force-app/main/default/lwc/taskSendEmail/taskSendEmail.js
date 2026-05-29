import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getTaskDetails from '@salesforce/apex/TaskSendEmailController.getTaskDetails';
import getContactDetails from '@salesforce/apex/TaskSendEmailController.getContactDetails';
import getWMGClientContacts from '@salesforce/apex/TaskSendEmailController.getWMGClientContacts';
import getOrgWideAddresses from '@salesforce/apex/TaskSendEmailController.getOrgWideAddresses';
import getEmailTemplates from '@salesforce/apex/TaskSendEmailController.getEmailTemplates';
import renderTemplate from '@salesforce/apex/TaskSendEmailController.renderTemplate';
import sendTaskEmail from '@salesforce/apex/TaskSendEmailController.sendTaskEmail';

const SIZE_LIMIT = 2 * 1024 * 1024; // 2MB

export default class TaskSendEmail extends LightningElement {

    @api recordId;

    @track isOpen = false;
    @track isLoading = false;
    @track selectedType = '';

    // WMG Team
    @track recipientName = '';
    @track recipientEmail = '';
    @track recipientLoaded = false;

    // WMG Clients
    @track clientList = [];
    @track clientsLoaded = false;

    @track showNoEmailError = false;

    // Email fields
    @track emailSubject = '';
    @track emailBody = '';
    @track ccInput = '';
    @track bccInput = '';
    @track selectedFromAddress = '';
    @track orgWideAddressOptions = [];

    // Template
    @track templateOptions = [];
    @track selectedTemplate = '';

    // Attachments — uploaded via lightning-file-upload
    @track uploadedFiles = [];

    taskData = null;

    // ─── Open / Close ────────────────────────────────────────────────

   connectedCallback() {
    this.handleOpen();
}

handleOpen() {
    this.resetState();
    this.isOpen = true;
    this.loadInitialData();
}

    handleClose() {
        this.isOpen = false;
        this.resetState();
    }

    resetState() {
        this.selectedType = '';
        this.recipientName = '';
        this.recipientEmail = '';
        this.recipientLoaded = false;
        this.clientList = [];
        this.clientsLoaded = false;
        this.showNoEmailError = false;
        this.emailSubject = '';
        this.emailBody = '';
        this.ccInput = '';
        this.bccInput = '';
        this.selectedFromAddress = '';
        this.selectedTemplate = '';
        this.uploadedFiles = [];
    }

    // ─── Load initial data ───────────────────────────────────────────

    async loadInitialData() {
        this.isLoading = true;
        console.log('taskid',this.recordId);
        try {
            const [task, addresses, templates] = await Promise.all([
                getTaskDetails({ taskId: this.recordId }),
                getOrgWideAddresses(),
                getEmailTemplates()
            ]);

            this.taskData = task;
            this.emailSubject = task.Subject || '';

            this.orgWideAddressOptions = addresses.map(a => ({
                label: a.DisplayName + ' <' + a.Address + '>',
                value: a.Id
            }));
            if (this.orgWideAddressOptions.length > 0) {
                this.selectedFromAddress = this.orgWideAddressOptions[0].value;
            }

            this.templateOptions = [
                { label: '-- None --', value: '' },
                ...templates.map(t => ({ label: t.Name, value: t.Id }))
            ];
            this._templates = templates;

        } catch (error) {
            this.showToast('Error', 'Failed to load data: ' + this.extractError(error), 'error');
        } finally {
            this.isLoading = false;
        }
    }

    // ─── Recipient Type ──────────────────────────────────────────────

    handleSelectWMGTeam() {
        this.selectedType = 'WMG Team';
        this.clientList = [];
        this.clientsLoaded = false;
        this.recipientLoaded = false;
        this.showNoEmailError = false;
        this.loadWMGTeam();
    }

    handleSelectWMGClient() {
        this.selectedType = 'WMG Client';
        this.recipientLoaded = false;
        this.recipientName = '';
        this.recipientEmail = '';
        this.showNoEmailError = false;
        this.loadWMGClients();
    }

    async loadWMGTeam() {
        if (!this.taskData?.Contact__c) {
            this.showNoEmailError = true;
            return;
        }
        this.isLoading = true;
        try {
            const contact = await getContactDetails({ contactId: this.taskData.Contact__c });
            if (contact && contact.Email) {
                this.recipientName = contact.Name;
                this.recipientEmail = contact.Email;
                this.recipientLoaded = true;
            } else {
                this.showNoEmailError = true;
            }
        } catch (e) {
            this.showToast('Error', this.extractError(e), 'error');
        } finally {
            this.isLoading = false;
        }
    }

    async loadWMGClients() {
        this.isLoading = true;
        try {
            const contacts = await getWMGClientContacts({ taskId: this.recordId });

            if (contacts && contacts.length > 0) {
                this.clientList = contacts.map(c => {
                    const parts = (c.Name || '').trim().split(' ');
                    const initials = parts.length >= 2
                        ? parts[0][0].toUpperCase() + parts[1][0].toUpperCase()
                        : (parts[0][0] || '?').toUpperCase();
                    const hasEmail = c.Email && c.Email.length > 0;
                    return {
                        id:      c.Id,
                        name:    c.Name || 'Unknown',
                        email:   c.Email || '',
                        initials: initials,
                        checked: hasEmail,
                        noEmail: !hasEmail
                    };
                });
                this.clientsLoaded = true;
                this.showNoEmailError = false;
            } else {
                this.showNoEmailError = true;
            }
        } catch (e) {
            this.showToast('Error', this.extractError(e), 'error');
        } finally {
            this.isLoading = false;
        }
    }

    // ─── Checkbox handlers ───────────────────────────────────────────

    handleClientCheck(event) {
        const id = event.target.dataset.id;
        const checked = event.detail.checked;
        this.clientList = this.clientList.map(c =>
            c.id === id ? { ...c, checked } : c
        );
    }

    handleSelectAll(event) {
        const checked = event.detail.checked;
        this.clientList = this.clientList.map(c => ({
            ...c, checked: c.noEmail ? false : checked
        }));
    }

    // ─── File Upload handlers ────────────────────────────────────────

    handleUploadFinished(event) {
        const newFiles = event.detail.files.map(file => ({
            documentId : file.documentId,
            name       : file.name,
            size       : file.size,
            isLarge    : file.size > SIZE_LIMIT,
            isSmall    : file.size <= SIZE_LIMIT
        }));
        this.uploadedFiles = [...this.uploadedFiles, ...newFiles];
    }

    removeFile(event) {
        const docId = event.currentTarget.dataset.id;
        this.uploadedFiles = this.uploadedFiles.filter(f => f.documentId !== docId);
    }

    // ─── Template selection ──────────────────────────────────────────

    async handleTemplateChange(event) {
        this.selectedTemplate = event.detail.value;
        if (!this.selectedTemplate) return;

        this.isLoading = true;
        try {
            const rendered = await renderTemplate({
                templateId: this.selectedTemplate,
                taskId: this.recordId
            });

            if (rendered) {
                this.emailSubject = rendered.Subject  || this.emailSubject;
                this.emailBody    = rendered.HtmlBody || rendered.Body || '';
            }
        } catch (e) {
            if (this._templates) {
                const tpl = this._templates.find(t => t.Id === this.selectedTemplate);
                if (tpl) {
                    this.emailSubject = tpl.Subject  || this.emailSubject;
                    this.emailBody    = tpl.HtmlBody || tpl.Body || '';
                }
            }
            this.showToast('Warning', 'Template loaded without merge fields resolved.', 'warning');
        } finally {
            this.isLoading = false;
        }
    }

    // ─── Field handlers ──────────────────────────────────────────────

    handleFromAddressChange(event) { this.selectedFromAddress = event.detail.value; }
    handleSubjectChange(event)     { this.emailSubject = event.detail.value; }
    handleBodyChange(event)        { this.emailBody = event.detail.value; }
    handleCcChange(event)          { this.ccInput = event.detail.value; }
    handleBccChange(event)         { this.bccInput = event.detail.value; }

    // ─── Send ────────────────────────────────────────────────────────

    async handleSendEmail() {
        if (!this.emailSubject) {
            this.showToast('Validation', 'Please enter a subject.', 'warning');
            return;
        }

        let toAddresses = [];
        if (this.selectedType === 'WMG Team') {
            if (!this.recipientEmail) {
                this.showToast('Validation', 'No email address available.', 'warning');
                return;
            }
            toAddresses = [this.recipientEmail];
        } else {
            toAddresses = this.clientList.filter(c => c.checked && c.email).map(c => c.email);
            if (toAddresses.length === 0) {
                this.showToast('Validation', 'Please select at least one client.', 'warning');
                return;
            }
        }

        const ccList  = this.ccInput  ? this.ccInput.split(',').map(e => e.trim()).filter(Boolean)  : [];
        const bccList = this.bccInput ? this.bccInput.split(',').map(e => e.trim()).filter(Boolean) : [];

        // All uploaded file document IDs — Apex decides attach vs link based on size
        const allDocumentIds = this.uploadedFiles.map(f => f.documentId);

        this.isLoading = true;
        try {
            await sendTaskEmail({
                toAddresses:        toAddresses,
                ccAddresses:        ccList,
                bccAddresses:       bccList,
                fromAddressId:      this.selectedFromAddress,
                subject:            this.emailSubject,
                htmlBody:           this.emailBody,
                plainBody:          this.emailBody.replace(/<[^>]+>/g, ''),
                taskId:             this.recordId,
                recipientType:      this.selectedType === 'WMG Team' ? 'WMG_Team' : 'WMG_Client',
                contentDocumentIds: allDocumentIds
            });

            const count = toAddresses.length;
            this.showToast('Success',
                count === 1
                    ? 'Email sent to ' + (this.recipientName || toAddresses[0]) + '!'
                    : 'Emails sent to ' + count + ' recipients!',
                'success');
            this.handleClose();
        } catch (e) {
            this.showToast('Error', 'Failed to send email: ' + this.extractError(e), 'error');
        } finally {
            this.isLoading = false;
        }
    }

    // ─── Computed ────────────────────────────────────────────────────

    get wmgTeamClass()   { return this.selectedType === 'WMG Team'   ? 'slds-button slds-button_brand' : 'slds-button slds-button_neutral'; }
    get wmgClientClass() { return this.selectedType === 'WMG Client' ? 'slds-button slds-button_brand' : 'slds-button slds-button_neutral'; }
    get isWMGTeam()      { return this.selectedType === 'WMG Team'; }
    get isWMGClient()    { return this.selectedType === 'WMG Client'; }

    get recipientInitials() {
        if (!this.recipientName) return '?';
        const p = this.recipientName.trim().split(' ');
        return p.length >= 2 ? p[0][0].toUpperCase() + p[1][0].toUpperCase() : p[0][0].toUpperCase();
    }

    get selectedClientCount()      { return this.clientList.filter(c => c.checked && c.email).length; }
    get selectedClientCountLabel() { return this.selectedClientCount + ' selected'; }
    get allClientsSelected()       { return this.clientList.length > 0 && this.clientList.filter(c => !c.noEmail).every(c => c.checked); }

    get showEmailFields() {
        return (this.isWMGTeam && this.recipientLoaded) ||
               (this.isWMGClient && this.clientsLoaded);
    }

    get smallFiles()    { return this.uploadedFiles.filter(f => f.isSmall); }
    get largeFiles()    { return this.uploadedFiles.filter(f => f.isLarge); }
    get hasSmallFiles() { return this.smallFiles.length > 0; }
    get hasLargeFiles() { return this.largeFiles.length > 0; }

    get isSendDisabled() {
        if (this.isLoading || !this.emailSubject || !this.selectedFromAddress) return true;
        if (this.isWMGTeam)   return !this.recipientLoaded;
        if (this.isWMGClient) return this.selectedClientCount === 0;
        return true;
    }

    // ─── Helpers ─────────────────────────────────────────────────────

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    extractError(error) {
        return error?.body?.message || error?.message || 'Unknown error';
    }
}