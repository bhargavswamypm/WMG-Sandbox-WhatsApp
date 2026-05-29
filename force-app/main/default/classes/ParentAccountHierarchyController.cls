public with sharing class ParentAccountHierarchyController {
    public class TreeNode {
        @AuraEnabled public String name;
        @AuraEnabled public String label;
        @AuraEnabled public String recordId;
        @AuraEnabled public Boolean expanded;
        @AuraEnabled public Boolean isCurrent;
        @AuraEnabled public List<TreeNode> items;
        public TreeNode(String name, String label, String recordId, Boolean expanded, Boolean isCurrent) {
            this.name = name;
            this.label = label;
            this.recordId = recordId;
            this.expanded = expanded;
            this.isCurrent = isCurrent;
            this.items = new List<TreeNode>();
        }
    }

    public class HierarchyResponse {
        @AuraEnabled public Id topAncestorId;
        @AuraEnabled public String topAncestorName;
        @AuraEnabled public TreeNode root;
    }

    // Lightweight container to carry Contact + Roles (from AccountContactRelation)
    private class ContactInfo {
        public Contact c;
        public String roles; // raw multi-picklist string (semicolon separated)
        public ContactInfo(Contact c, String roles) {
            this.c = c;
            this.roles = roles;
        }
    }

    /**
     * Public entry — returns a HierarchyResponse for the given recordId.
     * recordId may be an Account (001...), Contact (003...), or AccountContactRelation Id.
     */
    @AuraEnabled(cacheable=true)
    public static HierarchyResponse getHierarchy(Id recordId) {
        if (recordId == null) {
            throw new AuraHandledException('recordId is required.');
        }

        // -------------------------
        // 1) Resolve initial account set + current contact (if any)
        // -------------------------
        Set<Id> initialAccountSet = new Set<Id>();
        Id currentContactId = null;
        String prefix = String.valueOf(recordId).substring(0,3);

        // If Account id -> just show that account's tree
        if (prefix == '001') {
            initialAccountSet.add(recordId);
        } else {
            // Try to treat recordId as an ACR id first (safe try/catch)
            try {
                List<AccountContactRelation> acrCheck = [
                    SELECT AccountId, ContactId FROM AccountContactRelation WHERE Id = :recordId LIMIT 1
                ];
                if (!acrCheck.isEmpty()) {
                    currentContactId = acrCheck[0].ContactId;
                }
            } catch (Exception ex) {
                // ignore - not an ACR id or no access
            }

            // If still not resolved and it's a Contact id, set currentContactId
            if (currentContactId == null && prefix == '003') {
                currentContactId = recordId;
            }

            if (currentContactId != null) {
                // collect all accounts related via AccountContactRelation
                for (AccountContactRelation r : [
                    SELECT AccountId FROM AccountContactRelation WHERE ContactId = :currentContactId
                ]) {
                    if (r.AccountId != null) initialAccountSet.add(r.AccountId);
                }
                // include standard Contact.AccountId if present
                Contact c = [SELECT Id, AccountId FROM Contact WHERE Id = :currentContactId LIMIT 1];
                if (c.AccountId != null) initialAccountSet.add(c.AccountId);

                if (initialAccountSet.isEmpty()) {
                    throw new AuraHandledException('Contact is not related to any Account.');
                }
            } else {
                // not an Account, not a Contact, and not resolvable as ACR
                throw new AuraHandledException('recordId must be an Account, Contact, or AccountContactRelation Id.');
            }
        }

        // -------------------------
        // 2) For each initial account, find its top ancestor (unique set of top roots)
        // -------------------------
        Set<Id> topAncestorIds = new Set<Id>();
        for (Id aId : initialAccountSet) {
            Id top = getTopAncestorForAccount(aId);
            if (top != null) topAncestorIds.add(top);
        }

        if (topAncestorIds.isEmpty()) {
            throw new AuraHandledException('Unable to determine top ancestor for the provided account(s).');
        }

        // -------------------------
        // 3) BFS from each top ancestor to collect all accounts in those trees
        // -------------------------
        Map<Id, Account> basicInfo = new Map<Id, Account>();
        Map<Id, List<Account>> childrenByParent = new Map<Id, List<Account>>();
        Set<Id> allAccountIds = new Set<Id>();

        // seed basicInfo with top ancestors
        List<Account> seedAccounts = [
            SELECT Id, Name, Account_self_lookup__c, Phone, Email__c
            FROM Account
            WHERE Id IN :topAncestorIds
        ];
        for (Account t : seedAccounts) {
            basicInfo.put(t.Id, t);
            allAccountIds.add(t.Id);
        }

        // BFS down
        Set<Id> thisLevel = new Set<Id>();
        thisLevel.addAll(topAncestorIds);
        Integer safetyHops = 0;
        while (!thisLevel.isEmpty() && safetyHops < 200) {
            safetyHops++;
            List<Account> kids = [
                SELECT Id, Name, Account_self_lookup__c, Phone, Email__c
                FROM Account
                WHERE Account_self_lookup__c IN :thisLevel
                ORDER BY Name
                LIMIT 50000
            ];
            thisLevel.clear();
            for (Account a : kids) {
                basicInfo.put(a.Id, a);
                allAccountIds.add(a.Id);
                if (!childrenByParent.containsKey(a.Account_self_lookup__c)) {
                    childrenByParent.put(a.Account_self_lookup__c, new List<Account>());
                }
                childrenByParent.get(a.Account_self_lookup__c).add(a);
                thisLevel.add(a.Id);
            }
        }

        // -------------------------
        // 4) Query AccountContactRelation for all accounts collected to get contacts under each account
        //     Include Roles (multi-picklist) from the AccountContactRelation record.
        // -------------------------
        Map<Id, List<ContactInfo>> contactsByAccount = new Map<Id, List<ContactInfo>>();
        if (!allAccountIds.isEmpty()) {
            List<AccountContactRelation> acrs = [
                SELECT AccountId, ContactId, Roles,
                       Contact.FirstName, Contact.LastName, Contact.Phone, Contact.Email
                FROM AccountContactRelation
                WHERE AccountId IN :allAccountIds
                ORDER BY Contact.LastName, Contact.FirstName
            ];
            for (AccountContactRelation r : acrs) {
                if (r.ContactId == null) continue;
                Contact contactForMap = new Contact(
                    Id = r.ContactId,
                    FirstName = (r.Contact != null ? r.Contact.FirstName : null),
                    LastName  = (r.Contact != null ? r.Contact.LastName : null),
                    Phone     = (r.Contact != null ? r.Contact.Phone : null),
                    Email     = (r.Contact != null ? r.Contact.Email : null)
                );
                String rolesVal = (String)r.get('Roles'); // Roles is multi-picklist on AccountContactRelation
                ContactInfo ci = new ContactInfo(contactForMap, rolesVal);
                if (!contactsByAccount.containsKey(r.AccountId)) contactsByAccount.put(r.AccountId, new List<ContactInfo>());
                contactsByAccount.get(r.AccountId).add(ci);
            }
        }

        // -------------------------
        // 5) Build expandPath to expand trees down to each initial account and mark current contact
        // -------------------------
        Set<Id> expandPath = new Set<Id>();
        // For each initial account, walk upward using basicInfo if available, otherwise query
        for (Id acct : initialAccountSet) {
            Id cur = acct;
            Set<Id> guard = new Set<Id>();
            while (cur != null && !guard.contains(cur)) {
                guard.add(cur);
                expandPath.add(cur);
                Id parentId = null;
                if (basicInfo.containsKey(cur)) parentId = basicInfo.get(cur).Account_self_lookup__c;
                if (parentId == null) {
                    Account pa = [SELECT Account_self_lookup__c FROM Account WHERE Id = :cur LIMIT 1];
                    parentId = pa.Account_self_lookup__c;
                }
                cur = parentId;
            }
        }
        if (currentContactId != null) expandPath.add(currentContactId);

        // -------------------------
        // 6) Build virtual root and attach a subtree for each top ancestor
        // -------------------------
        TreeNode virtualRoot = new TreeNode('virtual_root', '', 'virtual_root', true, false);

        for (Id topId : topAncestorIds) {
            TreeNode subtree = buildAccountNode(topId, basicInfo, childrenByParent, contactsByAccount, expandPath, currentContactId, (initialAccountSet.size() == 1 ? initialAccountSet.iterator().next() : null));
            virtualRoot.items.add(subtree);
        }

        HierarchyResponse resp = new HierarchyResponse();
        resp.topAncestorId = (topAncestorIds.size() == 1 ? topAncestorIds.iterator().next() : null);
        resp.topAncestorName = '';
        resp.root = virtualRoot;
        return resp;
    }

    // -------------------------
    // Helper: find top-most ancestor for an account id (walks up parent chain)
    // -------------------------
    private static Id getTopAncestorForAccount(Id accountId) {
        if (accountId == null) return null;
        Account cur = [SELECT Id, Account_self_lookup__c FROM Account WHERE Id = :accountId LIMIT 1];
        Set<Id> visited = new Set<Id>();
        Id cursorId = cur.Id;
        Id parentId = cur.Account_self_lookup__c;
        while (parentId != null) {
            if (visited.contains(cursorId)) break;
            visited.add(cursorId);
            Account p = [SELECT Id, Account_self_lookup__c FROM Account WHERE Id = :parentId LIMIT 1];
            cursorId = p.Id;
            parentId = p.Account_self_lookup__c;
        }
        return cursorId;
    }

    // -------------------------
    // Recursive builder: account node -> child accounts -> contacts (contacts are leaves)
    // -------------------------
    private static TreeNode buildAccountNode(
        Id nodeId,
        Map<Id, Account> basicInfo,
        Map<Id, List<Account>> childrenByParent,
        Map<Id, List<ContactInfo>> contactsByAccount,
        Set<Id> expandPath,
        Id currentContactId,
        Id currentAccountId
    ) {
        Account a = basicInfo.get(nodeId);
        // Account label: Name — Phone  (only phone for account nodes)
        String accountLabel = (a != null ? a.Name : '');
        if (a != null && String.isNotBlank(a.Phone)) {
            accountLabel += ' — ' + a.Phone;
        }

        Boolean expanded = expandPath.contains(nodeId);
        Boolean isCurrentAccount = (currentAccountId != null && currentAccountId == nodeId);

        TreeNode node = new TreeNode(String.valueOf(nodeId), accountLabel, String.valueOf(nodeId), expanded, isCurrentAccount);

        // child accounts
        List<Account> kids = childrenByParent.get(nodeId);
        if (kids != null) {
            for (Account child : kids) {
                node.items.add(buildAccountNode(child.Id, basicInfo, childrenByParent, contactsByAccount, expandPath, currentContactId, currentAccountId));
            }
        }

        // contacts under this account (leaves). Contact label: Contact: Name — <Roles> — <Phone>
        List<ContactInfo> cis = contactsByAccount.get(nodeId);
        if (cis != null) {
            for (ContactInfo ci : cis) {
                Contact c = ci.c;
                String contactDisplayName = '';
                if (String.isNotBlank(c.FirstName)) contactDisplayName += c.FirstName + ' ';
                if (String.isNotBlank(c.LastName)) contactDisplayName += c.LastName;
                contactDisplayName = contactDisplayName.trim();
                if (contactDisplayName == '') contactDisplayName = '(No Name)';

                String contactLabel = 'Contact: ' + contactDisplayName;
                // append Roles from ACR (multi-picklist string); omit if blank
                if (String.isNotBlank(ci.roles)) {
                    // roles is semicolon-separated; show as-is or replace ';' with ', '
                    String rolesForLabel = ci.roles.replaceAll(';', ', ');
                    contactLabel += ' — ' + rolesForLabel;
                }
                // append phone if present
                if (c != null && String.isNotBlank(c.Phone)) {
                    contactLabel += ' — ' + c.Phone;
                }

                Boolean isCurrent = (currentContactId != null && currentContactId == c.Id);
                node.items.add(new TreeNode(String.valueOf(c.Id), contactLabel, String.valueOf(c.Id), false, isCurrent));
            }
        }

        return node;
    }
}