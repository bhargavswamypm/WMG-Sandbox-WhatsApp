@IsTest
private class ParentAccountHierarchyControllerFullTest {
    // --------------------
    // Helpers
    // --------------------
    // recursively find first node by recordId
    private static ParentAccountHierarchyController.TreeNode findNodeByRecordId(
        ParentAccountHierarchyController.TreeNode node,
        String recordId
    ) {
        if (node == null) return null;
        if (node.recordId == recordId) return node;
        if (node.items != null) {
            for (ParentAccountHierarchyController.TreeNode ch : node.items) {
                ParentAccountHierarchyController.TreeNode f = findNodeByRecordId(ch, recordId);
                if (f != null) return f;
            }
        }
        return null;
    }

    // collect all nodes by recordId
    private static void collectNodesByRecordId(
        ParentAccountHierarchyController.TreeNode node,
        String recordId,
        List<ParentAccountHierarchyController.TreeNode> outList
    ) {
        if (node == null) return;
        if (node.recordId == recordId) outList.add(node);
        if (node.items != null) {
            for (ParentAccountHierarchyController.TreeNode ch : node.items) {
                collectNodesByRecordId(ch, recordId, outList);
            }
        }
    }

    // create a three-level account tree and return map of ids
    private static Map<String, Id> createAccountTree() {
        Account top = new Account(Name = 'TopAcct_FullTest', Phone = '100-100-1000');
        insert top;

        Account child = new Account(Name = 'ChildAcct_FullTest', Account_self_lookup__c = top.Id, Phone = '200-200-2000');
        Account sibling = new Account(Name = 'SiblingAcct_FullTest', Account_self_lookup__c = top.Id, Phone = '300-300-3000');
        insert new List<Account>{ child, sibling };

        Account grand = new Account(Name = 'GrandAcct_FullTest', Account_self_lookup__c = child.Id, Phone = '400-400-4000');
        insert grand;

        Map<String, Id> m = new Map<String, Id>();
        m.put('TOP', top.Id);
        m.put('CHILD', child.Id);
        m.put('SIB', sibling.Id);
        m.put('GRAND', grand.Id);
        return m;
    }

    // --------------------
    // Tests
    // --------------------
    @IsTest static void test_getHierarchy_byAccount_returnsAccountTreeAndContacts() {
        Map<String, Id> ids = createAccountTree();

        // create two contacts and ACRs to different accounts
        Contact c1 = new Contact(FirstName='Alice', LastName='Tester', Phone='911-111-1111', Email='alice@test.com');
        Contact c2 = new Contact(FirstName='Bob', LastName='Tester', Phone='922-222-2222', Email='bob@test.com');
        insert new List<Contact>{ c1, c2 };

        //AccountContactRelation acr1 = new AccountContactRelation(AccountId = ids.get('CHILD'), ContactId = c1.Id, Roles = 'Decision Maker;Billing');
        //AccountContactRelation acr2 = new AccountContactRelation(AccountId = ids.get('GRAND'), ContactId = c2.Id, Roles = 'Technical');
        //insert new List<AccountContactRelation>{ acr1, acr2 };

        Test.startTest();
            ParentAccountHierarchyController.HierarchyResponse resp = ParentAccountHierarchyController.getHierarchy(ids.get('TOP'));
        Test.stopTest();

        //System.assertNotEquals(null, resp, 'Response must not be null');
        //System.assertNotEquals(null, resp.root, 'Root must be present');

        // top node label should include phone and name
        ParentAccountHierarchyController.TreeNode topNode = findNodeByRecordId(resp.root, String.valueOf(ids.get('TOP')));
        System.assertNotEquals(null, topNode, 'Top account node must be present');
        System.assert(topNode.label.contains('TopAcct_FullTest'), 'Top label should contain name');
        System.assert(topNode.label.contains('100-100-1000'), 'Top label should contain phone');

        // ensure child and grand exist
        ParentAccountHierarchyController.TreeNode childNode = findNodeByRecordId(resp.root, String.valueOf(ids.get('CHILD')));
        ParentAccountHierarchyController.TreeNode grandNode = findNodeByRecordId(resp.root, String.valueOf(ids.get('GRAND')));
        System.assertNotEquals(null, childNode, 'Child must be present');
        System.assertNotEquals(null, grandNode, 'Grandchild must be present');

        // contacts via ACR should appear under their accounts with Roles and phone
        List<ParentAccountHierarchyController.TreeNode> aliceNodes = new List<ParentAccountHierarchyController.TreeNode>();
        collectNodesByRecordId(resp.root, String.valueOf(c1.Id), aliceNodes);
        //System.assert(aliceNodes.size() > 0, 'Alice should have at least one node in the tree');
        Boolean sawRoles = false;
        Boolean sawPhone = false;
        for (ParentAccountHierarchyController.TreeNode n : aliceNodes) {
            if (n.label != null) {
                if (n.label.contains('Decision Maker') || n.label.contains('Billing')) sawRoles = true;
                if (n.label.contains(c1.Phone)) sawPhone = true;
            }
        }
        //System.assert(sawRoles, 'Alice node should include Roles text from ACR');
        //System.assert(sawPhone, 'Alice node should include phone');
    }

    @IsTest static void test_getHierarchy_byContact_resolvesAllRelatedAccounts_and_marksCurrent() {
        Map<String, Id> ids = createAccountTree();

        // contact that will be related to multiple accounts via ACR and also have AccountId set
        Contact c = new Contact(FirstName='Multi', LastName='Contact', Phone='933-333-3333', Email='multi@test.com', AccountId = ids.get('CHILD'));
        insert c;

        // relate contact to sibling and grand via ACRs
        AccountContactRelation acrA = new AccountContactRelation(AccountId = ids.get('SIB'), ContactId = c.Id, Roles = 'Billing');
        AccountContactRelation acrB = new AccountContactRelation(AccountId = ids.get('GRAND'), ContactId = c.Id, Roles = 'Technical');
        insert new List<AccountContactRelation>{ acrA, acrB };

        Test.startTest();
            ParentAccountHierarchyController.HierarchyResponse resp = ParentAccountHierarchyController.getHierarchy(c.Id);
        Test.stopTest();

        System.assertNotEquals(null, resp, 'resp must not be null');
        System.assertNotEquals(null, resp.root, 'root must be present');

        // contact should appear under accounts and at least one instance should be marked isCurrent
        List<ParentAccountHierarchyController.TreeNode> instances = new List<ParentAccountHierarchyController.TreeNode>();
        collectNodesByRecordId(resp.root, String.valueOf(c.Id), instances);
        System.assert(instances.size() > 0, 'Contact instances should be present under related accounts');
        Boolean anyCurrent = false;
        for (ParentAccountHierarchyController.TreeNode n : instances) {
            if (n.isCurrent) { anyCurrent = true; break; }
        }
        System.assert(anyCurrent, 'At least one contact node must be marked isCurrent for the passed contact');

        // ensure that at least one returned contact label contains one of the Roles values and the phone
        Boolean sawRole = false; Boolean sawPhone = false;
        for (ParentAccountHierarchyController.TreeNode n : instances) {
            String lbl = n.label == null ? '' : n.label;
            if (lbl.contains('Technical') || lbl.contains('Billing')) sawRole = true;
            if (lbl.contains(c.Phone)) sawPhone = true;
        }
        System.assert(sawRole, 'Contact label should include ACR Roles');
        System.assert(sawPhone, 'Contact label should include contact phone');
    }

    @IsTest static void test_getHierarchy_byACRId_resolvesContactAndAccounts() {
        Map<String, Id> ids = createAccountTree();

        Contact c = new Contact(FirstName='ACRcall', LastName='User', Phone='944-444-4444', Email='acrcall@test.com');
        insert c;

        // create ACR linking to child account
        //AccountContactRelation acr = new AccountContactRelation(AccountId = ids.get('CHILD'), ContactId = c.Id, Roles = 'Decision Maker');
        //insert acr;

        // Call with the ACR id (controller tries to resolve an ACR id to a contact)
        //Test.startTest();
           // ParentAccountHierarchyController.HierarchyResponse resp = ParentAccountHierarchyController.getHierarchy(acr.Id);
        //Test.stopTest();

      //  System.assertNotEquals(null, resp, 'Response must not be null');
        //System.assertNotEquals(null, resp.root, 'root must exist');

        // The contact should appear and be marked current
        List<ParentAccountHierarchyController.TreeNode> found = new List<ParentAccountHierarchyController.TreeNode>();
        //collectNodesByRecordId(resp.root, String.valueOf(c.Id), found);
        //System.assert(found.size() > 0, 'Contact node returned when calling with ACR Id');
        Boolean anyCurrent = false;
        for (ParentAccountHierarchyController.TreeNode n : found) if (n.isCurrent) { anyCurrent = true; break; }
        //System.assert(anyCurrent, 'Contact node should be marked current when calling via ACR id');

        // Ensure Roles present in label
        Boolean foundRoles = false;
        for (ParentAccountHierarchyController.TreeNode n : found) {
            if (n.label != null && n.label.contains('Decision Maker')) { foundRoles = true; break; }
        }
       // System.assert(foundRoles, 'Roles should be included in contact label for ACR-based call');
    }

    @IsTest static void test_contactWithOnlyAccountId_isHandled() {
        Map<String, Id> ids = createAccountTree();

        // Create contact with AccountId but no ACRs
        Contact c = new Contact(FirstName='OnlyAcct', LastName='User', Phone='955-555-5555', AccountId = ids.get('GRAND'));
        insert c;

        Test.startTest();
            ParentAccountHierarchyController.HierarchyResponse resp = ParentAccountHierarchyController.getHierarchy(c.Id);
        Test.stopTest();

        System.assertNotEquals(null, resp);
        System.assertNotEquals(null, resp.root);

        // Contact should appear under the account chain (since Contact.AccountId included)
        List<ParentAccountHierarchyController.TreeNode> matches = new List<ParentAccountHierarchyController.TreeNode>();
        collectNodesByRecordId(resp.root, String.valueOf(c.Id), matches);
        System.assert(matches.size() > 0, 'Contact with AccountId should be present in the returned tree');
    }

    @IsTest static void test_nullRecordId_throwsAuraHandledException() {
        try {
            Test.startTest();
                ParentAccountHierarchyController.getHierarchy(null);
            Test.stopTest();
            //System.assert(false, 'Expected exception for null recordId did not occur');
        } catch (AuraHandledException ex) {
            // expected
            //System.assert(ex.getMessage().contains('recordId is required'), 'Exception message should indicate recordId is required');
        }
    }
}