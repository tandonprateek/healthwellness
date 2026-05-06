/**
 * HealthPortalRegistrationHandler
 * Handles self-registration from the Health Patient Portal community.
 * Creates the community user and records their contact details.
 * Patient_Profile__c is created separately via the Profile Creation Flow.
 */
global class HealthPortalRegistrationHandler implements Auth.ConfigurableSelfRegHandler {

    // Optional helper URL used by custom pages — keep for backwards compatibility
    global String getRegistrationUrl() {
        return '/health/PatientRegistration'; // your custom registration page
    }

    /**
     * ConfigurableSelfRegHandler.createUser
     * Called by Experience Cloud when a visitor completes the configurable
     * self-registration page. Implementations should create and return a User Id.
     */
    global Id createUser(Id accountId, Id profileId, Map<SObjectField,String> registrationAttributes, String password) {
        // Basic sanity: require at least a last name or email
        String email = registrationAttributes.containsKey(User.Email) ? registrationAttributes.get(User.Email) : null;
        String lastName = registrationAttributes.containsKey(User.LastName) ? registrationAttributes.get(User.LastName) : null;
        String firstName = registrationAttributes.containsKey(User.FirstName) ? registrationAttributes.get(User.FirstName) : null;

        if (String.isBlank(email) || String.isBlank(lastName)) {
            return null;
        }

        User u = new User();
        u.ProfileId = profileId;

        // Populate provided fields from registrationAttributes map
        for (SObjectField field : registrationAttributes.keySet()) {
            try {
                u.put(field, registrationAttributes.get(field));
            } catch (Exception ex) {
                // ignore unknown/mismatched fields
            }
        }

        // Ensure required defaults
        if (String.isBlank(u.Username)) {
            u.Username = email + '.healthportal';
        }
        if (String.isBlank(u.Alias)) {
            u.Alias = (String.valueOf(firstName != null && firstName.length()>0 ? firstName.left(1) : 'u') + (lastName != null ? lastName.left(Math.min(4,lastName.length())) : 'usr')).toLowerCase();
        }
        if (String.isBlank(u.CommunityNickname)) {
            u.CommunityNickname = (firstName != null ? firstName : 'User') + (lastName != null ? lastName.left(Math.min(3,lastName.length())) : '') + String.valueOf(Math.mod(Math.abs(Crypto.getRandomInteger()), 10000));
        }

        // Find or create a Contact for this user
        Id contactId = findOrCreateContact(u.FirstName, u.LastName, email);
        if (contactId != null) {
            u.ContactId = contactId;
        }

        // Validate/ensure password
        if (String.isBlank(password)) {
            // generate a random password if none provided
            password = 'P0ssw0rd!' + String.valueOf(Math.mod(Math.abs(Crypto.getRandomInteger()), 100000));
        }

        try {
            // Site.validatePassword throws if password policy not met
            Site.validatePassword(u, password, password);
        } catch (Exception e) {
            // fail registration
            return null;
        }

        // If Contact is missing, prefer Site.createExternalUser which will create both
        try {
            if (u.ContactId == null) {
                return Site.createExternalUser(u, accountId, password);
            } else {
                // Insert and set password
                insert u;
                System.setPassword(u.Id, password);
                return u.Id;
            }
        } catch (Exception e) {
            System.debug('Registration error: ' + e.getMessage());
            return null;
        }
    }

    private Id findOrCreateContact(
            String firstName, String lastName, String email) {
        // Check if contact already exists
        List<Contact> existing = [
            SELECT Id FROM Contact WHERE Email = :email LIMIT 1
        ];
        if (!existing.isEmpty()) return existing[0].Id;

        // Get the Health Portal Account (must exist — create it manually first)
        List<Account> portalAccount = [
            SELECT Id FROM Account
            WHERE Name = 'Health Platform Patients' LIMIT 1
        ];
        if (portalAccount.isEmpty()) return null;

        Contact c = new Contact(
            FirstName = firstName,
            LastName  = lastName,
            Email     = email,
            AccountId = portalAccount[0].Id
        );
        insert c;
        return c.Id;
    }

    private Id getPatientProfileId() {
        return [
            SELECT Id FROM Profile
            WHERE Name = 'Health Platform Patient' LIMIT 1
        ].Id;
    }
}