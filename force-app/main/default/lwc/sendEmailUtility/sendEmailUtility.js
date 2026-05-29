import { LightningElement, api, wire } from 'lwc';
import { CloseActionScreenEvent } from 'lightning/actions';
import getToEmail from '@salesforce/apex/SendEmailController.getToEmail';
import getEmailTemplates from '@salesforce/apex/SendEmailController.getEmailTemplates';
import getTemplateById from '@salesforce/apex/SendEmailController.getTemplateById';
import getFromAddresses from '@salesforce/apex/SendEmailController.getFromAddresses';
import sendEmail from '@salesforce/apex/SendEmailController.sendEmail';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

const ONE_MB = 1048576;

export default class SendEmail extends LightningElement {
    @api recordId;

    toAddress  = '';
    ccAddress  = '';
    bccAddress = 'dravidb123@gmail.com';
    subject    = '';
    body       = '';

    templates            = [];
    selectedTemplateId;
    fromOptions          = [];
    selectedFromAddressId;

    uploadedFiles        = [];

    /* ─────────────────────────────────────────
       GETTERS
    ───────────────────────────────────────── */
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

    /* ─────────────────────────────────────────
       WIRE DATA
    ───────────────────────────────────────── */
    @wire(getFromAddresses)
    wiredFromAddresses({ data }) {
        if (data) {
            this.fromOptions = data.map(email => ({
                label: email.displayName
                    ? `${email.displayName} <${email.address}>`
                    : email.address,
                value: email.id
            }));
            this.selectedFromAddressId = this.fromOptions[0]?.value;
        }
    }

    @wire(getToEmail, { opportunityId: '$recordId' })
    wiredEmail({ data }) {
        if (data) {
            this.toAddress = data;
        }
    }

    @wire(getEmailTemplates)
    wiredTemplates({ data }) {
        if (data) {
            this.templates = data.map(t => ({
                label: t.Name,
                value: t.Id
            }));
        }
    }

    /* ─────────────────────────────────────────
       HANDLERS
    ───────────────────────────────────────── */
    handleToAddress(event) {
        this.toAddress = event.target.value;
    }

    handleChange(event) {
        this[event.target.name] = event.target.value;
    }

    handleFromChange(event) {
        this.selectedFromAddressId = event.detail.value;
    }

    handleTemplateChange(event) {
        this.selectedTemplateId = event.detail.value;
        getTemplateById({ templateId: this.selectedTemplateId })
            .then(result => {
                this.subject = result.Subject;
                this.body    = result.HtmlValue || result.Body;
            })
            .catch(() => {
                this.showToast('Error', 'Failed to load template', 'error');
            });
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

    /* ─────────────────────────────────────────
       SEND EMAIL
    ───────────────────────────────────────── */
    handleSend() {
        if (!this.toAddress) {
            return this.showToast('Cannot Send', 'No recipient email address found', 'error');
        }

        sendEmail({
            opportunityId      : this.recordId,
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
            this.showToast('Success', 'Email sent successfully', 'success');
            this.uploadedFiles = [];

            // Close Quick Action modal after 1.5s
            setTimeout(() => {
                this.dispatchEvent(new CloseActionScreenEvent());
            }, 1500);
        })
        .catch(err => {
            this.showToast('Error', err.body?.message || 'Failed to send email', 'error');
        });
    }

    /* ─────────────────────────────────────────
       UTILS
    ───────────────────────────────────────── */
    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}