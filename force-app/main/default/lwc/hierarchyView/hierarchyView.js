import { LightningElement, api, wire, track } from 'lwc';
import getHierarchy from '@salesforce/apex/ParentAccountHierarchyController.getHierarchy';
import { NavigationMixin } from 'lightning/navigation';

export default class AccountHierarchy extends NavigationMixin(LightningElement) {
    @api recordId;
    @track treeItems = [];
    @track root = null;
    @track loading = true;
    @track error = null;
    @track multipleRoots = false;

    @wire(getHierarchy, { recordId: '$recordId' })
    wiredHierarchy({ error, data }) {
        this.loading = false;
        if (data) {
            this.error = null;
            this.root = data.root;
            // If virtual_root then show its children as separate trees
            if (this.root && this.root.name === 'virtual_root') {
                // decorated children become individual trees
                const children = this.root.items.map(r => this.decorateForTree(r));
                // Also add a header property for each top-level tree to display above the tree in the template
                this.treeItems = children.map(ch => {
                    return {
                        name: ch.name,
                        label: ch.label,
                        header: ch.label || '',
                        items: ch.items,
                        expanded: ch.expanded
                    };
                });
                this.multipleRoots = this.treeItems.length > 1;
            } else {
                // Single root path
                const decorated = this.decorateForTree(this.root);
                // lightning-tree expects top-level items array; keep consistent with single-tree usage
                this.treeItems = [decorated];
                this.multipleRoots = false;
            }
        } else if (error) {
            this.error = this.parseError(error);
            this.root = null;
            this.treeItems = [];
            this.multipleRoots = false;
        }
    }

    decorateForTree(node) {
        // Prefix marker for current nodes
        const displayLabel = (node.isCurrent ? '🔷 ' : '') + (node.label || '');
        // lightning-tree expects items array; we keep structure intact
        const out = {
            label: displayLabel,
            name: node.name,
            expanded: node.expanded || false,
            items: []
        };
        if (node.items && node.items.length) {
            out.items = node.items.map(n => this.decorateForTree(n));
        }
        return out;
    }

    handleSelect(event) {
        const selected = event.detail.name;
        if (!selected) return;
        const prefix = selected.substring(0,3);
        let objectApi = 'Account';
        if (prefix === '003') objectApi = 'Contact';
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: selected,
                objectApiName: objectApi,
                actionName: 'view'
            }
        });
    }

    parseError(err) {
        try {
            if (Array.isArray(err.body)) {
                return err.body.map(e => e.message).join(', ');
            } else if (err.body && err.body.message) {
                return err.body.message;
            } else if (err.message) {
                return err.message;
            }
        } catch (e) {}
        return 'An unexpected error occurred';
    }
}