import { LightningElement, track, api } from 'lwc';
import searchContacts from '@salesforce/apex/OpportunityStageMappingController.searchContacts';

export default class ContactLookup extends LightningElement {
    @track searchKey = '';
    @track contacts = [];
    @track showDropdown = false;
    @api selectedContactId;
    @api selectedContactName;

    handleSearch(event) {
        this.searchKey = event.target.value;
        this.fetchContacts();
    }

    showAllContacts() {
        this.searchKey = '';
        this.fetchContacts();
    }

    fetchContacts() {
        if (this.searchKey.length >= 0) {
            searchContacts({ searchKey: this.searchKey })
                .then(result => {
                    this.contacts = result;
                    this.showDropdown = result.length > 0;
                })
                .catch(error => {
                    console.error('Error fetching contacts:', error);
                    this.contacts = [];
                    this.showDropdown = false;
                });
        } else {
            this.showDropdown = false;
        }
    }

    handleSelect(event) {
        const contactId = event.currentTarget.dataset.id;
        const contactName = event.currentTarget.dataset.name;
        this.selectedContactId = contactId;
        this.selectedContactName = contactName;
        this.showDropdown = false;

        this.dispatchEvent(
            new CustomEvent('contactselected', {
                detail: { contactId, contactName }
            })
        );
    }
}