import { LightningElement, api, wire } from 'lwc';
import { CloseActionScreenEvent }      from 'lightning/actions';
import getCaseEmailDetails from '@salesforce/apex/CaseSendEmailController.getCaseEmailDetails';
import getEmailTemplates   from '@salesforce/apex/CaseSendEmailController.getEmailTemplates';
import getTemplateById     from '@salesforce/apex/CaseSendEmailController.getTemplateById';
import getFromAddresses    from '@salesforce/apex/CaseSendEmailController.getFromAddresses';
import sendEmail           from '@salesforce/apex/CaseSendEmailController.sendEmail';
import { ShowToastEvent }  from 'lightning/platformShowToastEvent';

const ONE_MB = 1048576;

export default class CaseSendEmail extends LightningElement {
    @api recordId;

    toAddress  = '';
    subject    = '';
    body       = '';
    ccAddress  = '';
    bccAddress = 'support@wmggroup.in';

    templates             = [];
    selectedTemplateId;

    fromOptions           = [];
    selectedFromAddressId;

    uploadedFiles         = [];
    caseStatus;

    /* ---------------- GETTERS ---------------- */

    get smallFiles() {
        return this.uploadedFiles.filter(f => f.size <= ONE_MB);
    }

    get largeFiles() {
        return this.uploadedFiles.filter(f => f.size > ONE_MB);
    }

    get hasSmallFiles() {
        return this.smallFiles.length > 0;
    }

    get hasLargeFiles() {
        return this.largeFiles.length > 0;
    }

    get hasUploadedFiles() {
        return this.uploadedFiles.length > 0;
    }

    /* ---------------- WIRE DATA ---------------- */

    @wire(getCaseEmailDetails, { caseId: '$recordId' })
    wiredCase({ data, error }) {
        if (data) {
            this.caseStatus = data.status;
            this.toAddress  = data.email;
        }
        if (error) {
            this.showToast('Error', 'Failed to load case details', 'error');
        }
    }

    @wire(getFromAddresses)
    wiredFrom({ data, error }) {
        if (data) {
            this.fromOptions = data.map(o => ({
                label: o.displayName
                    ? `${o.displayName} <${o.address}>`
                    : o.address,
                value: o.id
            }));
            this.selectedFromAddressId = this.fromOptions[0]?.value;
        }
        if (error) {
            this.showToast('Error', 'Failed to load from addresses', 'error');
        }
    }

    @wire(getEmailTemplates)
    wiredTemplates({ data, error }) {
        if (data) {
            this.templates = data.map(t => ({
                label: t.Name,
                value: t.Id
            }));
        }
        if (error) {
            this.showToast('Error', 'Failed to load templates', 'error');
        }
    }

    /* ---------------- HANDLERS ---------------- */

    handleFromChange(e) {
        this.selectedFromAddressId = e.detail.value;
    }

    handleTemplateChange(e) {
        this.selectedTemplateId = e.detail.value;
        getTemplateById({ templateId: this.selectedTemplateId })
            .then(res => {
                this.subject = res.Subject;
                this.body    = res.HtmlValue || res.Body;
            })
            .catch(() => {
                this.showToast('Error', 'Failed to load template', 'error');
            });
    }

    handleChange(e) {
        this[e.target.name] = e.target.value;
    }

    handleUploadFinished(event) {
        this.uploadedFiles = event.detail.files.map(file => ({
            documentId : file.documentId,
            name       : file.name,
            size       : file.size,
            isLarge    : file.size > ONE_MB,
            url        : `${window.location.origin}/sfc/servlet.shepherd/document/download/${file.documentId}`
        }));
    }

    removeFile(event) {
        const docId = event.currentTarget.dataset.id;
        this.uploadedFiles = this.uploadedFiles.filter(f => f.documentId !== docId);
    }

    /* ---------------- SEND ---------------- */

    handleSend() {
        if (this.caseStatus !== 'New') {
            this.showToast(
                'Cannot Send',
                'Email can only be sent when Case Status is New',
                'error'
            );
            return;
        }

        if (!this.toAddress) {
            this.showToast('Cannot Send', 'No recipient email address found', 'error');
            return;
        }

        sendEmail({
            caseId             : this.recordId,
            templateId         : this.selectedTemplateId || null,
            toAddress          : this.toAddress,
            ccAddress          : this.ccAddress,
            bccAddress         : this.bccAddress,
            subject            : this.subject,
            body               : this.body,
            orgWideEmailId     : this.selectedFromAddressId || null,
            contentDocumentIds : this.uploadedFiles.map(f => f.documentId)
        })
        .then(() => {
            // Show success toast
            this.showToast('Success', 'Email sent successfully', 'success');
            this.uploadedFiles = [];

            // Close the Quick Action modal after 1.5s so user sees the toast
            setTimeout(() => {
                this.dispatchEvent(new CloseActionScreenEvent());
            }, 1500);
        })
        .catch(err => {
            this.showToast('Error', err.body?.message || 'Failed to send email', 'error');
        });
    }

    /* ---------------- UTILS ---------------- */

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}